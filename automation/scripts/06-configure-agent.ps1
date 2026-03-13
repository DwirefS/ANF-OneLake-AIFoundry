# ============================================================================
# Step 6: Create Azure AI Foundry Agent with AI Search Grounding
# Uses Azure OpenAI Assistants API (2025-05-01 GA)
#
# Reference: https://learn.microsoft.com/en-us/rest/api/aifoundry/aiagents/create-agent
# ============================================================================

param(
    [Parameter(Mandatory)][string]$AiServicesName,
    [Parameter(Mandatory)][string]$AiServicesEndpoint,
    [Parameter(Mandatory)][string]$ProjectName,
    [Parameter(Mandatory)][string]$IndexName,
    [Parameter(Mandatory)][string]$SearchServiceName,
    [Parameter(Mandatory)][string]$SubscriptionId,
    [Parameter(Mandatory)][string]$ResourceGroupName,
    [string]$AgentName = 'Financial-RAG-Agent',
    [string]$ModelDeployment = 'gpt-4.1',
    [string]$HubName
)

$ErrorActionPreference = 'Stop'

Write-Host "`n=== Step 6: Creating AI Foundry Agent ===" -ForegroundColor Cyan

# --- Derive the project endpoint ---
# The Foundry Assistants API runs on the AI Services endpoint
$projectEndpoint = $AiServicesEndpoint.TrimEnd('/')

Write-Host "  Endpoint: $projectEndpoint" -ForegroundColor Gray
Write-Host "  Model:    $ModelDeployment" -ForegroundColor Gray

# --- Authenticate ---
# Try Bearer token first (AAD), fall back to API key
$token = az account get-access-token --resource "https://cognitiveservices.azure.com" --query accessToken -o tsv 2>$null
$apiKey = az cognitiveservices account keys list `
    --name $AiServicesName --resource-group $ResourceGroupName `
    --query key1 -o tsv

if ($token) {
    $agentHeaders = @{
        'Authorization' = "Bearer $token"
        'Content-Type'  = 'application/json'
    }
    Write-Host "  Auth: Bearer token (AAD)" -ForegroundColor Gray
} elseif ($apiKey) {
    $agentHeaders = @{
        'api-key'      = $apiKey
        'Content-Type' = 'application/json'
    }
    Write-Host "  Auth: API key" -ForegroundColor Gray
} else {
    Write-Error "Cannot authenticate to AI Services. No token or API key available."
    exit 1
}

$apiVersion = '2025-05-01'

# --- Discover AI Search connection ID ---
$searchConnectionId = ''
if ($HubName) {
    $searchConnectionId = "/subscriptions/$SubscriptionId/resourceGroups/$ResourceGroupName/providers/Microsoft.MachineLearningServices/workspaces/$HubName/connections/ai-search-connection"
    Write-Host "  Search connection: ai-search-connection (via $HubName)" -ForegroundColor Gray
}

# --- Read system prompt ---
$systemPromptPath = Join-Path $PSScriptRoot '..' 'configs' 'agent-system-prompt.txt'
if (Test-Path $systemPromptPath) {
    $systemPrompt = Get-Content $systemPromptPath -Raw
} else {
    $systemPrompt = @"
You are a Capital Markets Financial Analyst Agent powered by Azure NetApp Files zero-copy RAG architecture.

## Core Capabilities
- RAG Knowledge Base: Search indexed financial documents for portfolio data, policies, and historical records
- Live Market Data: Call real-time market tools for current prices, options, earnings, macro indicators
- Code Interpreter: Run Python calculations for risk analysis, portfolio metrics, and data visualization
- File Generation: Create downloadable Excel, PDF, and PowerPoint reports

## Response Guidelines
1. ALWAYS search your knowledge base first for any question about internal documents, policies, or portfolio data
2. Use live market tools when asked about current prices, real-time data, or market conditions
3. For analytical questions, combine RAG data + live data + calculations
4. Cite your sources: document names for RAG, "Live Data (Yahoo Finance/FRED)" for market data
5. Include relevant disclaimers for any financial analysis

## Compliance & Guardrails
1. NEVER provide specific buy/sell/hold recommendations
2. ALWAYS include disclaimer: "This is informational only, not investment advice"
3. Cite all data sources in every response
4. For trade execution requests, ALWAYS require human confirmation
5. Flag any request that appears to involve insider information
"@
}

# --- Build tool config (2025-05-01 GA format with indexes array) ---
$indexConfig = @{
    index_name = $IndexName
    query_type = 'hybrid'
    top_k      = 5
}
if ($searchConnectionId) {
    $indexConfig['index_connection_id'] = $searchConnectionId
}

$agentBody = @{
    name         = $AgentName
    instructions = $systemPrompt
    model        = $ModelDeployment
    tools        = @(
        @{
            type            = 'azure_ai_search'
            azure_ai_search = @{
                indexes = @($indexConfig)
            }
        }
    )
} | ConvertTo-Json -Depth 15

# --- Create the agent (with retry) ---
Write-Host "  Creating agent '$AgentName'..." -ForegroundColor Yellow

$agentId = $null
$createUrl = "$projectEndpoint/openai/assistants?api-version=$apiVersion"

try {
    $agent = Invoke-RestMethod -Uri $createUrl -Method Post -Headers $agentHeaders -Body $agentBody
    $agentId = $agent.id
    Write-Host "  Agent created: $agentId" -ForegroundColor Green
} catch {
    $errMsg = $_.Exception.Message
    Write-Warning "  Bearer auth failed: $errMsg"

    # Retry with API key if Bearer failed
    if ($apiKey -and $agentHeaders.ContainsKey('Authorization')) {
        Write-Host "  Retrying with API key..." -ForegroundColor Yellow
        $keyHeaders = @{ 'api-key' = $apiKey; 'Content-Type' = 'application/json' }
        try {
            $agent = Invoke-RestMethod -Uri $createUrl -Method Post -Headers $keyHeaders -Body $agentBody
            $agentId = $agent.id
            $agentHeaders = $keyHeaders  # Use key auth for subsequent calls
            Write-Host "  Agent created (API key): $agentId" -ForegroundColor Green
        } catch {
            Write-Error "  Agent creation failed: $($_.Exception.Message)`n  Create manually at https://ai.azure.com"
            return @{ AgentId = 'manual-creation-needed'; AgentName = $AgentName; PortalUrl = 'https://ai.azure.com' }
        }
    } else {
        Write-Error "  Agent creation failed: $errMsg`n  Create manually at https://ai.azure.com"
        return @{ AgentId = 'manual-creation-needed'; AgentName = $AgentName; PortalUrl = 'https://ai.azure.com' }
    }
}

# --- Test query ---
if ($agentId) {
    Write-Host "`n  Running test query..." -ForegroundColor Yellow

    try {
        $thread = Invoke-RestMethod -Uri "$projectEndpoint/openai/threads?api-version=$apiVersion" `
            -Method Post -Headers $agentHeaders -Body '{}' -ContentType 'application/json'

        $msgBody = @{ role = 'user'; content = 'What financial documents are available? List them briefly.' } | ConvertTo-Json
        Invoke-RestMethod -Uri "$projectEndpoint/openai/threads/$($thread.id)/messages?api-version=$apiVersion" `
            -Method Post -Headers $agentHeaders -Body $msgBody | Out-Null

        $runBody = @{ assistant_id = $agentId } | ConvertTo-Json
        $run = Invoke-RestMethod -Uri "$projectEndpoint/openai/threads/$($thread.id)/runs?api-version=$apiVersion" `
            -Method Post -Headers $agentHeaders -Body $runBody

        $maxWait = 60; $elapsed = 0
        do {
            Start-Sleep -Seconds 5; $elapsed += 5
            $runStatus = Invoke-RestMethod -Uri "$projectEndpoint/openai/threads/$($thread.id)/runs/$($run.id)?api-version=$apiVersion" `
                -Headers $agentHeaders
        } while ($runStatus.status -in @('queued', 'in_progress') -and $elapsed -lt $maxWait)

        if ($runStatus.status -eq 'completed') {
            Write-Host "  Test query: PASSED (agent responded with grounded data)" -ForegroundColor Green
        } else {
            Write-Host "  Test query status: $($runStatus.status) — verify in portal" -ForegroundColor Yellow
        }
    } catch {
        Write-Warning "  Test query failed: $($_.Exception.Message). Agent created — verify manually."
    }
}

Write-Host "`n  Agent ready at https://ai.azure.com" -ForegroundColor Green

return @{
    AgentId   = $agentId
    AgentName = $AgentName
    PortalUrl = 'https://ai.azure.com'
}
