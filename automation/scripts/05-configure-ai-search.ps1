# ============================================================================
# Step 5: Configure Azure AI Search (Data Source, Index, Skillset, Indexer)
# Uses AI Search REST API
# ============================================================================

param(
    [Parameter(Mandatory)][string]$SearchServiceEndpoint,
    [Parameter(Mandatory)][string]$SearchAdminKey,
    [Parameter(Mandatory)][string]$FabricWorkspaceId,
    [Parameter(Mandatory)][string]$LakehouseId,
    [Parameter(Mandatory)][string]$AiServicesEndpoint,
    [Parameter(Mandatory)][string]$AiServicesKey,
    [string]$IndexName = 'rag-workshop-index',
    [string]$ConfigsPath
)

$ErrorActionPreference = 'Stop'

Write-Host "`n=== Step 5: Configuring Azure AI Search ===" -ForegroundColor Cyan

if (-not $ConfigsPath) {
    $ConfigsPath = Join-Path $PSScriptRoot '..' 'configs'
}

$searchHeaders = @{
    'api-key'      = $SearchAdminKey
    'Content-Type' = 'application/json'
}

$apiVersion = '2024-11-01-preview'   # Required for OneLake data source type

# --- Step 5.1: Create Data Source ---
Write-Host "  Creating OneLake data source..." -ForegroundColor Yellow

# OneLake data source configuration.
# NOTE (DtestAI reference): Subfolder queries (e.g. 'Files/bucket-name') DO work
# in some configurations. If your shortcut puts data in a subfolder, set
# $ShortcutSubfolder accordingly. Otherwise leave empty to enumerate all Files/.
$datasourceBody = @{
    name        = 'onelake-datasource'
    type        = 'onelake'
    credentials = @{
        connectionString = "ResourceId=$FabricWorkspaceId"
    }
    container   = @{
        name  = $LakehouseId
        query = ''   # Set to 'Files/{subfolder}' if targeting a specific shortcut path
    }
} | ConvertTo-Json -Depth 10

try {
    Invoke-RestMethod -Uri "$SearchServiceEndpoint/datasources/onelake-datasource?api-version=$apiVersion" `
        -Method Put -Headers $searchHeaders -Body $datasourceBody
    Write-Host "  Data source created." -ForegroundColor Green
} catch {
    Write-Error "Failed to create data source: $($_.Exception.Message)"
    throw
}

# --- Step 5.2: Create Index (MUST be before Skillset when using index projections) ---
Write-Host "  Creating search index '$IndexName'..." -ForegroundColor Yellow

$indexConfig = Get-Content (Join-Path $ConfigsPath 'ai-search-index.json') -Raw
$indexConfig = $indexConfig -replace '\{INDEX_NAME\}', $IndexName
$indexConfig = $indexConfig -replace '\{AI_SERVICES_ENDPOINT\}', ($AiServicesEndpoint -replace '/$', '')

try {
    Invoke-RestMethod -Uri "$SearchServiceEndpoint/indexes/$IndexName`?api-version=$apiVersion" `
        -Method Put -Headers $searchHeaders -Body $indexConfig
    Write-Host "  Index created." -ForegroundColor Green
} catch {
    Write-Error "Failed to create index: $($_.Exception.Message)"
    throw
}

# --- Step 5.3: Create Skillset (Standard Content Extraction + Vectorization) ---
# NOTE: Index must exist before skillset because index projections reference
#       the target index. The API validates the index exists on skillset creation.
#
# ARCHITECTURE DECISION (Session 12+ finding):
#   Document Intelligence Layout skill does NOT work reliably with HTML invoices
#   or plain-text files (CSV, TXT). It produces empty extractedContent for HTML
#   and throws InvalidContent errors for CSV/TXT. Instead, we use the standard
#   content extraction path: /document/content → SplitSkill → Embedding.
#   The indexer's dataToExtract='contentAndMetadata' already strips HTML tags
#   and extracts text, which the SplitSkill can chunk directly.
Write-Host "  Creating skillset with standard content extraction + vectorization..." -ForegroundColor Yellow

$skillsetBody = @{
    name        = 'rag-workshop-skillset'
    description = 'Skillset: standard content extraction, text chunking, and vector embeddings'
    skills      = @(
        # Skill 1: Split — Chunk the extracted content into pages for embedding
        # Uses /document/content (populated by indexer's contentAndMetadata extraction)
        @{
            '@odata.type' = '#Microsoft.Skills.Text.SplitSkill'
            name          = 'text-splitter'
            description   = 'Split document content into chunks for vectorization'
            context       = '/document'
            inputs        = @(
                @{ name = 'text'; source = '/document/content' }
            )
            outputs       = @(
                @{ name = 'textItems'; targetName = 'chunks' }
            )
            textSplitMode    = 'pages'
            maximumPageLength = 2000
            pageOverlapLength = 500
        }
        # Skill 2: Embedding — Generate 3072-dimensional vector representations
        @{
            '@odata.type' = '#Microsoft.Skills.Text.AzureOpenAIEmbeddingSkill'
            name          = 'embedding'
            description   = 'Generate 3072-dimensional embeddings for each chunk'
            context       = '/document/chunks/*'
            modelName     = 'text-embedding-3-large'
            resourceUri   = $AiServicesEndpoint
            apiKey        = $AiServicesKey
            deploymentId  = 'text-embedding-3-large'
            inputs        = @(
                @{ name = 'text'; source = '/document/chunks/*' }
            )
            outputs       = @(
                @{ name = 'embedding'; targetName = 'vector' }
            )
        }
    )
    cognitiveServices = @{
        '@odata.type' = '#Microsoft.Azure.Search.CognitiveServicesByKey'
        key           = $AiServicesKey
    }
    indexProjections = @{
        selectors = @(
            @{
                targetIndexName    = $IndexName
                parentKeyFieldName = 'parent_id'
                sourceContext      = '/document/chunks/*'
                mappings           = @(
                    @{ name = 'chunk'; source = '/document/chunks/*' }
                    @{ name = 'vector'; source = '/document/chunks/*/vector' }
                    @{ name = 'title'; source = '/document/metadata_storage_name' }
                    @{ name = 'source_url'; source = '/document/metadata_storage_path' }
                )
            }
        )
        parameters = @{
            projectionMode = 'skipIndexingParentDocuments'
        }
    }
} | ConvertTo-Json -Depth 20

try {
    Invoke-RestMethod -Uri "$SearchServiceEndpoint/skillsets/rag-workshop-skillset?api-version=$apiVersion" `
        -Method Put -Headers $searchHeaders -Body $skillsetBody
    Write-Host "  Skillset created." -ForegroundColor Green
} catch {
    Write-Error "Failed to create skillset: $($_.Exception.Message)"
    throw
}

# --- Step 5.4: Create Indexer ---
Write-Host "  Creating indexer..." -ForegroundColor Yellow

$indexerBody = @{
    name             = 'rag-workshop-indexer'
    dataSourceName   = 'onelake-datasource'
    targetIndexName  = $IndexName
    skillsetName     = 'rag-workshop-skillset'
    parameters       = @{
        maxFailedItems         = 10
        maxFailedItemsPerBatch = 5
        configuration = @{
            dataToExtract = 'contentAndMetadata'
            # DtestAI reference uses parsingMode='text'. Use 'default' for HTML-heavy
            # content (strips HTML tags), or 'text' if files are primarily plain text.
            parsingMode   = 'default'
        }
    }
    fieldMappings = @(
        @{
            sourceFieldName = 'metadata_storage_path'
            targetFieldName = 'source_url'
            mappingFunction = @{
                name = 'base64Encode'
            }
        }
    )
} | ConvertTo-Json -Depth 10

try {
    Invoke-RestMethod -Uri "$SearchServiceEndpoint/indexers/rag-workshop-indexer?api-version=$apiVersion" `
        -Method Put -Headers $searchHeaders -Body $indexerBody
    Write-Host "  Indexer created." -ForegroundColor Green
} catch {
    Write-Error "Failed to create indexer: $($_.Exception.Message)"
    throw
}

# --- Step 5.5: Run the indexer ---
Write-Host "  Running indexer..." -ForegroundColor Yellow
try {
    Invoke-RestMethod -Uri "$SearchServiceEndpoint/indexers/rag-workshop-indexer/run?api-version=$apiVersion" `
        -Method Post -Headers $searchHeaders
} catch {
    Write-Warning "Failed to trigger indexer run: $($_.Exception.Message). Indexer may run on schedule."
}

# --- Wait for indexer to complete ---
Write-Host "  Waiting for indexer to complete..." -ForegroundColor Yellow
$maxWaitSeconds = 300
$elapsed = 0

do {
    Start-Sleep -Seconds 10
    $elapsed += 10
    $status = Invoke-RestMethod -Uri "$SearchServiceEndpoint/indexers/rag-workshop-indexer/status?api-version=$apiVersion" `
        -Headers $searchHeaders
    $execStatus = $status.lastResult.status
    Write-Host "    Indexer status: $execStatus ($elapsed`s)" -ForegroundColor Gray
} while ($execStatus -eq 'inProgress' -and $elapsed -lt $maxWaitSeconds)

if ($execStatus -in @('success', 'transientFailure')) {
    $processed = $status.lastResult.itemsProcessed
    $failed    = $status.lastResult.itemsFailed
    Write-Host "  Indexer completed. Processed: $processed, Failed: $failed" -ForegroundColor Green
    if ($failed -gt 0) {
        Write-Host "  Some items failed (expected for CSV/TXT files). Check errors in portal." -ForegroundColor Yellow
    }
    # Verify index has documents
    $docCount = Invoke-RestMethod -Uri "$SearchServiceEndpoint/indexes/$IndexName/docs/`$count?api-version=$apiVersion" -Headers $searchHeaders
    Write-Host "  Index document count (chunks): $docCount" -ForegroundColor Cyan
} else {
    Write-Warning "  Indexer status: $execStatus. Check Azure portal for details."
}

return @{
    IndexName = $IndexName
}
