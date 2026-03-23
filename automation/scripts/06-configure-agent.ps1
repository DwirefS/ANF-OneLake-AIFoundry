# ============================================================================
# Step 6: Configure Microsoft Foundry AI Agent with AI Search RAG Grounding
#
# Reference implementation: DtestAI resource group (read-only)
#   - CognitiveServices account: kind=AIServices, sku=S0, identity=SystemAssigned
#   - CognitiveServices project: accounts/{name}/projects/{project-name}
#   - AI Search connection: category=CognitiveSearch, authType=ApiKey
#   - API version for projects: 2025-06-01
#
# This script:
#   6.0 — Authentication and key retrieval
#   6.1 — Ensure CognitiveServices account prerequisites (identity, allowProjectManagement)
#   6.2 — Create CognitiveServices project (new Foundry approach)
#   6.3 — Create AI Search connection under CognitiveServices account
#   6.4 — Create Foundry Agent with azure_ai_search tool
#   6.5 — Validate RAG grounding (Agent thread or Chat Completions "On Your Data" fallback)
#   6.6 — Generate reusable RAG query helper
# ============================================================================

param(
    [Parameter(Mandatory)][string]$AiServicesName,
    [Parameter(Mandatory)][string]$IndexName,
    [Parameter(Mandatory)][string]$SearchServiceEndpoint,
    [Parameter(Mandatory)][string]$SearchServiceName,
    [Parameter(Mandatory)][string]$SubscriptionId,
    [Parameter(Mandatory)][string]$ResourceGroupName,
    [string]$ProjectName = 'ragworkshop-project',
    [string]$AgentName = 'Financial-RAG-Agent',
    [string]$ModelDeployment = 'gpt-4.1',
    [string]$EmbeddingDeployment = 'text-embedding-3-large',
    [string]$SemanticConfig = 'semantic-config',
    [int]$TopNDocuments = 5,
    [string]$KeyVaultName,
    [string]$ConfigsPath
)

$ErrorActionPreference = 'Stop'

Write-Host "`n=== Step 6: Configuring Microsoft Foundry AI Agent ===" -ForegroundColor Cyan

if (-not $ConfigsPath) {
    $ConfigsPath = Join-Path $PSScriptRoot '..' 'configs'
}

# ============================================================================
# 6.0  Authentication
# ============================================================================
Write-Host "`n  --- Step 6.0: Authenticating ---" -ForegroundColor Yellow

$oaiEndpoint = "https://$AiServicesName.openai.azure.com"
$foundryEndpoint = "https://$AiServicesName.services.ai.azure.com"
$cogEndpoint = "https://$AiServicesName.cognitiveservices.azure.com"
$armBase = "https://management.azure.com/subscriptions/$SubscriptionId/resourceGroups/$ResourceGroupName"
$cogAccountPath = "$armBase/providers/Microsoft.CognitiveServices/accounts/$AiServicesName"

# API key — prefer Key Vault, fall back to az CLI
$apiKey = $null
if ($KeyVaultName) {
    try {
        $apiKey = az keyvault secret show --vault-name $KeyVaultName --name 'ai-services-key' --query value -o tsv 2>$null
        Write-Host "  API key: from Key Vault '$KeyVaultName'" -ForegroundColor Gray
    } catch {}
}
if (-not $apiKey) {
    $apiKey = az cognitiveservices account keys list `
        --name $AiServicesName --resource-group $ResourceGroupName `
        --query key1 -o tsv
    Write-Host "  API key: from az cognitiveservices" -ForegroundColor Gray
}
if (-not $apiKey) { Write-Error "Cannot retrieve API key for '$AiServicesName'."; throw }

$headers = @{ 'api-key' = $apiKey; 'Content-Type' = 'application/json' }

# AI Search key
$searchKey = $null
if ($KeyVaultName) {
    try {
        $searchKey = az keyvault secret show --vault-name $KeyVaultName --name 'search-admin-key' --query value -o tsv 2>$null
        Write-Host "  Search key: from Key Vault '$KeyVaultName'" -ForegroundColor Gray
    } catch {}
}
if (-not $searchKey) {
    $searchKey = az search admin-key show `
        --service-name $SearchServiceName --resource-group $ResourceGroupName `
        --query primaryKey -o tsv
    Write-Host "  Search key: from az search" -ForegroundColor Gray
}
if (-not $searchKey) { Write-Error "Cannot retrieve AI Search admin key."; throw }

# ARM token for management plane calls
$armToken = az account get-access-token --resource "https://management.azure.com" --query accessToken -o tsv
$armHeaders = @{ 'Authorization' = "Bearer $armToken"; 'Content-Type' = 'application/json' }

Write-Host "  Endpoints:" -ForegroundColor Gray
Write-Host "    OpenAI:  $oaiEndpoint" -ForegroundColor Gray
Write-Host "    Foundry: $foundryEndpoint" -ForegroundColor Gray

# Read system prompt
$systemPromptPath = Join-Path $ConfigsPath 'agent-system-prompt.txt'
if (Test-Path $systemPromptPath) {
    $systemPrompt = Get-Content $systemPromptPath -Raw
    Write-Host "  System prompt: loaded from config" -ForegroundColor Gray
} else {
    $systemPrompt = @"
You are a Capital Markets Financial Analyst Agent powered by Azure NetApp Files zero-copy RAG architecture.
Always search your knowledge base first. Cite source documents. Include disclaimers for financial analysis.
"@
    Write-Host "  System prompt: using embedded default" -ForegroundColor Gray
}

# ============================================================================
# 6.1  Ensure CognitiveServices Account Prerequisites
#      Reference: DtestAI uses kind=AIServices, identity=SystemAssigned,
#      allowProjectManagement=true
# ============================================================================
Write-Host "`n  --- Step 6.1: Ensuring CognitiveServices prerequisites ---" -ForegroundColor Yellow

$cogApiVersion = '2024-10-01'

# Check current state
$account = az rest --method get --url "$cogAccountPath`?api-version=$cogApiVersion" -o json | ConvertFrom-Json
$currentIdentity = $account.identity.type
$currentAllowPM = $account.properties.allowProjectManagement

Write-Host "  Current identity: $currentIdentity" -ForegroundColor Gray
Write-Host "  Current allowProjectManagement: $currentAllowPM" -ForegroundColor Gray

# Enable SystemAssigned identity if not set
if ($currentIdentity -ne 'SystemAssigned') {
    Write-Host "  Enabling SystemAssigned managed identity..." -ForegroundColor Yellow
    az rest --method patch --url "$cogAccountPath`?api-version=$cogApiVersion" `
        --body '{"identity":{"type":"SystemAssigned"}}' -o none
    Write-Host "  Identity enabled. Waiting 30s for propagation..." -ForegroundColor Yellow
    Start-Sleep -Seconds 30
} else {
    Write-Host "  SystemAssigned identity: already enabled" -ForegroundColor Green
}

# Enable allowProjectManagement if not set
if ($currentAllowPM -ne $true) {
    Write-Host "  Enabling allowProjectManagement..." -ForegroundColor Yellow
    az rest --method patch --url "$cogAccountPath`?api-version=$cogApiVersion" `
        --body '{"properties":{"allowProjectManagement":true}}' -o none
    Write-Host "  allowProjectManagement enabled. Waiting 15s for propagation..." -ForegroundColor Yellow
    Start-Sleep -Seconds 15
} else {
    Write-Host "  allowProjectManagement: already enabled" -ForegroundColor Green
}

# ============================================================================
# 6.2  Create CognitiveServices Project
#      Reference: DtestAI uses api-version=2025-06-01 for accounts/projects
#      Project inherits kind=AIServices from parent, no separate SKU needed
# ============================================================================
Write-Host "`n  --- Step 6.2: Creating CognitiveServices project '$ProjectName' ---" -ForegroundColor Yellow

$projectApiVersion = '2025-06-01'
$projectUrl = "$cogAccountPath/projects/$ProjectName`?api-version=$projectApiVersion"

# Check if project already exists
$projectExists = $false
try {
    $existingProject = az rest --method get --url $projectUrl -o json 2>$null | ConvertFrom-Json
    if ($existingProject.name) {
        $projectExists = $true
        Write-Host "  Project already exists: $($existingProject.name)" -ForegroundColor Green
    }
} catch {}

if (-not $projectExists) {
    $projectBody = @{
        location   = (az group show --name $ResourceGroupName --query location -o tsv)
        properties = @{}
        tags       = @{
            product_line = 'ANF'
            purpose      = 'Zero-Copy RAG Workshop'
        }
    } | ConvertTo-Json -Depth 5

    try {
        $project = az rest --method put --url $projectUrl `
            --body $projectBody -o json | ConvertFrom-Json
        Write-Host "  Project created: $($project.name)" -ForegroundColor Green

        # Wait for provisioning
        $maxWait = 120; $elapsed = 0
        do {
            Start-Sleep -Seconds 10; $elapsed += 10
            $projCheck = az rest --method get --url $projectUrl -o json 2>$null | ConvertFrom-Json
            $projState = $projCheck.properties.provisioningState
            Write-Host "    Provisioning: $projState ($elapsed`s)" -ForegroundColor Gray
        } while ($projState -eq 'Creating' -and $elapsed -lt $maxWait)

        if ($projState -ne 'Succeeded') {
            Write-Warning "  Project provisioning state: $projState. Continuing..."
        }
    } catch {
        Write-Warning "  Project creation failed: $($_.Exception.Message)"
        Write-Host "  This may require feature registration. Falling back to Chat Completions." -ForegroundColor Yellow
    }
}

# ============================================================================
# 6.3  Create AI Search Connection under CognitiveServices Account
#      Pattern: CognitiveSearch connection with ApiKey auth
#      Reference: Validated against working CognitiveServices-based project
# ============================================================================
Write-Host "`n  --- Step 6.3: Creating AI Search connection ---" -ForegroundColor Yellow

$connName = 'ai-search-connection'
$connApiVersion = '2025-06-01'
$connUrl = "$cogAccountPath/connections/$connName`?api-version=$connApiVersion"

# Check if connection exists
$connExists = $false
try {
    $existingConn = az rest --method get --url $connUrl -o json 2>$null | ConvertFrom-Json
    if ($existingConn.name) {
        $connExists = $true
        Write-Host "  Connection already exists: $connName" -ForegroundColor Green
    }
} catch {}

if (-not $connExists) {
    $connBody = @{
        properties = @{
            category   = 'CognitiveSearch'
            target     = "$SearchServiceEndpoint/"
            authType   = 'ApiKey'
            credentials = @{
                key = $searchKey
            }
        }
    } | ConvertTo-Json -Depth 5

    try {
        az rest --method put --url $connUrl --body $connBody -o none
        Write-Host "  AI Search connection created: $connName" -ForegroundColor Green
    } catch {
        Write-Warning "  Connection creation failed: $($_.Exception.Message)"
    }
}

# Build the connection resource ID for the agent's azure_ai_search tool
$searchConnectionId = "/subscriptions/$SubscriptionId/resourceGroups/$ResourceGroupName/providers/Microsoft.CognitiveServices/accounts/$AiServicesName/connections/$connName"

# ============================================================================
# 6.4  Create Foundry Agent with azure_ai_search Tool
#      Uses the Foundry Agent Service endpoint (.services.ai.azure.com)
#      Falls back to basic assistant on .openai.azure.com if Foundry unavailable
# ============================================================================
Write-Host "`n  --- Step 6.4: Creating Foundry Agent ---" -ForegroundColor Yellow

$agentId = $null
$agentCreated = $false

# --- Attempt 1: Foundry Agent Service with azure_ai_search tool ---
$agentBody = @{
    name         = $AgentName
    instructions = $systemPrompt
    model        = $ModelDeployment
    tools        = @(
        @{
            type            = 'azure_ai_search'
            azure_ai_search = @{
                indexes = @(
                    @{
                        index_connection_id = $searchConnectionId
                        index_name          = $IndexName
                        query_type          = 'vector_semantic_hybrid'
                        top_k               = $TopNDocuments
                    }
                )
            }
        }
        @{ type = 'code_interpreter' }
    )
} | ConvertTo-Json -Depth 15

# Try multiple endpoint patterns for Foundry Agent Service
$agentEndpoints = @(
    "$foundryEndpoint/openai/assistants?api-version=2025-05-01"
    "$oaiEndpoint/openai/assistants?api-version=2025-05-01"
)

foreach ($url in $agentEndpoints) {
    if ($agentCreated) { break }
    Write-Host "  Trying: $url" -ForegroundColor Gray
    try {
        $agent = Invoke-RestMethod -Uri $url -Method Post -Headers $headers -Body $agentBody
        $agentId = $agent.id
        $agentCreated = $true
        Write-Host "  Agent created with azure_ai_search tool: $agentId" -ForegroundColor Green
    } catch {
        Write-Host "  Failed: $($_.Exception.Message)" -ForegroundColor Gray
    }
}

# --- Attempt 2: Basic assistant (code_interpreter only, no azure_ai_search) ---
if (-not $agentCreated) {
    Write-Host "  Foundry Agent Service unavailable. Creating basic assistant..." -ForegroundColor Yellow
    $basicBody = @{
        name         = $AgentName
        instructions = $systemPrompt
        model        = $ModelDeployment
        tools        = @( @{ type = 'code_interpreter' } )
    } | ConvertTo-Json -Depth 10

    try {
        $agent = Invoke-RestMethod -Uri "$oaiEndpoint/openai/assistants?api-version=2025-05-01" `
            -Method Post -Headers $headers -Body $basicBody
        $agentId = $agent.id
        Write-Host "  Basic assistant created: $agentId (without azure_ai_search)" -ForegroundColor Yellow
        Write-Host "  RAG grounding will be provided via Chat Completions 'On Your Data'" -ForegroundColor Yellow
    } catch {
        Write-Warning "  Assistant creation also failed: $($_.Exception.Message)"
        Write-Host "  Continuing to RAG validation — assistant is optional." -ForegroundColor Yellow
    }
}

# ============================================================================
# 6.5  Validate RAG Grounding
#      If agent has azure_ai_search, test via thread/run.
#      Otherwise, validate via Chat Completions "On Your Data" (proven approach).
# ============================================================================
Write-Host "`n  --- Step 6.5: Validating RAG Grounding ---" -ForegroundColor Yellow

$ragValidated = $false

# --- Chat Completions "On Your Data" validation (works on standard OpenAI endpoint) ---
Write-Host "  Validating via Chat Completions 'On Your Data'..." -ForegroundColor Yellow

$chatBody = @{
    messages = @(
        @{ role = 'system'; content = $systemPrompt }
        @{ role = 'user'; content = 'What financial documents are available? List the vendors and invoice amounts.' }
    )
    model = $ModelDeployment
    data_sources = @(
        @{
            type = 'azure_search'
            parameters = @{
                endpoint               = $SearchServiceEndpoint
                index_name             = $IndexName
                authentication         = @{ type = 'api_key'; key = $searchKey }
                query_type             = 'vector_semantic_hybrid'
                embedding_dependency   = @{ type = 'deployment_name'; deployment_name = $EmbeddingDeployment }
                semantic_configuration = $SemanticConfig
                top_n_documents        = $TopNDocuments
            }
        }
    )
} | ConvertTo-Json -Depth 15

$chatUrl = "$oaiEndpoint/openai/deployments/$ModelDeployment/chat/completions?api-version=2024-12-01-preview"

try {
    $chatResponse = Invoke-RestMethod -Uri $chatUrl -Method Post -Headers $headers -Body $chatBody
    $responseContent = $chatResponse.choices[0].message.content

    if ($responseContent -and $responseContent.Length -gt 50) {
        $ragValidated = $true
        Write-Host "  RAG validation: PASSED" -ForegroundColor Green
        Write-Host "  Response preview:" -ForegroundColor Gray
        Write-Host "    $($responseContent.Substring(0, [Math]::Min(200, $responseContent.Length)))..." -ForegroundColor Gray
        if ($responseContent -match '\[doc\d+\]' -or $chatResponse.choices[0].message.context) {
            Write-Host "  Citations: Present (grounded response confirmed)" -ForegroundColor Green
        }
    } else {
        Write-Warning "  RAG returned short/empty response. Check index has documents."
    }
} catch {
    Write-Warning "  RAG validation failed: $($_.Exception.Message)"
}

# ============================================================================
# 6.6  Generate Reusable RAG Query Helper
# ============================================================================
Write-Host "`n  --- Step 6.6: Generating reusable RAG query helper ---" -ForegroundColor Yellow

$helperScript = @"
# ============================================================================
# RAG Query Helper — Chat Completions "On Your Data"
# Generated by 06-configure-agent.ps1
#
# Usage:
#   . ./rag-query-helper.ps1
#   Invoke-RagQuery -Question "What invoices are available?"
#
# Architecture: ANF Object REST API (S3-Compatible) -> Fabric OneLake -> AI Search -> Model
# ============================================================================

function Invoke-RagQuery {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]`$Question,
        [string]`$OaiEndpoint = '$oaiEndpoint',
        [string]`$Model = '$ModelDeployment',
        [string]`$SearchEndpoint = '$SearchServiceEndpoint',
        [string]`$SearchIndex = '$IndexName',
        [string]`$Embedding = '$EmbeddingDeployment',
        [string]`$SemanticCfg = '$SemanticConfig',
        [int]`$TopN = $TopNDocuments,
        [string]`$KvName = '$KeyVaultName'
    )

    `$oaiKey = az keyvault secret show --vault-name `$KvName --name 'ai-services-key' --query value -o tsv
    `$srchKey = az keyvault secret show --vault-name `$KvName --name 'search-admin-key' --query value -o tsv
    `$hdrs = @{ 'api-key' = `$oaiKey; 'Content-Type' = 'application/json' }

    `$body = @{
        messages = @(
            @{ role = 'system'; content = 'You are a financial auditor AI agent.' }
            @{ role = 'user'; content = `$Question }
        )
        model = `$Model
        data_sources = @(
            @{
                type = 'azure_search'
                parameters = @{
                    endpoint             = `$SearchEndpoint
                    index_name           = `$SearchIndex
                    authentication       = @{ type = 'api_key'; key = `$srchKey }
                    query_type           = 'vector_semantic_hybrid'
                    embedding_dependency = @{ type = 'deployment_name'; deployment_name = `$Embedding }
                    semantic_configuration = `$SemanticCfg
                    top_n_documents      = `$TopN
                }
            }
        )
    } | ConvertTo-Json -Depth 15

    `$url = "`$OaiEndpoint/openai/deployments/`$Model/chat/completions?api-version=2024-12-01-preview"
    `$resp = Invoke-RestMethod -Uri `$url -Method Post -Headers `$hdrs -Body `$body
    return `$resp.choices[0].message.content
}

Write-Host "RAG query helper loaded. Use: Invoke-RagQuery -Question 'your question here'" -ForegroundColor Cyan
"@

$helperPath = Join-Path $PSScriptRoot 'rag-query-helper.ps1'
$helperScript | Out-File -FilePath $helperPath -Encoding utf8 -Force
Write-Host "  Helper script saved: $helperPath" -ForegroundColor Green

# ============================================================================
# Return
# ============================================================================
Write-Host "`n  Agent configuration complete." -ForegroundColor Green
Write-Host "    Agent ID:          $agentId" -ForegroundColor Gray
Write-Host "    Agent has Search:  $agentCreated" -ForegroundColor Gray
Write-Host "    RAG Validated:     $ragValidated" -ForegroundColor Gray
Write-Host "    Model:             $ModelDeployment" -ForegroundColor Gray
Write-Host "    Index:             $IndexName" -ForegroundColor Gray
Write-Host "    Project:           $ProjectName" -ForegroundColor Gray

return @{
    AgentId           = $agentId
    AgentName         = $AgentName
    AgentHasSearch    = $agentCreated
    RagValidated      = $ragValidated
    ProjectName       = $ProjectName
    ModelDeployment   = $ModelDeployment
    IndexName         = $IndexName
    HelperScript      = $helperPath
    SearchConnectionId = $searchConnectionId
}
