# ============================================================================
# Step 1: Register Required Azure Resource Providers and Preview Features
# Matches lab_guide.md Sections 1.3 and 1.4
# ============================================================================

param(
    [Parameter(Mandatory)][string]$SubscriptionId
)

$ErrorActionPreference = 'Stop'

Write-Host "`n=== Step 1: Registering Resource Providers ===" -ForegroundColor Cyan

az account set --subscription $SubscriptionId

# --- 1.3: Resource Providers ---
$providers = @(
    'Microsoft.NetApp',
    'Microsoft.Search',
    'Microsoft.CognitiveServices',
    'Microsoft.MachineLearningServices',
    'Microsoft.Fabric',
    'Microsoft.Storage',
    'Microsoft.KeyVault'
)

foreach ($provider in $providers) {
    $state = az provider show --namespace $provider --query "registrationState" -o tsv 2>$null
    if ($state -ne 'Registered') {
        Write-Host "  Registering $provider..." -ForegroundColor Yellow
        az provider register --namespace $provider --wait
    } else {
        Write-Host "  $provider already registered." -ForegroundColor Green
    }
}

# --- 1.4: Preview Features for ANF Object REST API ---
Write-Host "`n  Registering ANF Object REST API preview features..." -ForegroundColor Cyan

$features = @(
    'ANFEnableObjectRESTAPI',
    'ANFEnableS3ReadOnly'
)

foreach ($feature in $features) {
    $featureState = az feature show --namespace Microsoft.NetApp --name $feature --query "properties.state" -o tsv 2>$null
    if ($featureState -ne 'Registered') {
        Write-Host "  Registering Microsoft.NetApp/$feature..." -ForegroundColor Yellow
        az feature register --namespace Microsoft.NetApp --name $feature
        Write-Host "  Feature registration submitted. State: Registering" -ForegroundColor Yellow
        Write-Host "  NOTE: Preview features may take up to 1 week for initial approval." -ForegroundColor Gray
        Write-Host "  Check status: az feature show --namespace Microsoft.NetApp --name $feature" -ForegroundColor Gray
    } else {
        Write-Host "  Microsoft.NetApp/$feature already registered." -ForegroundColor Green
    }
}

# Re-register Microsoft.NetApp to propagate feature flags
Write-Host "  Re-registering Microsoft.NetApp to propagate feature flags..." -ForegroundColor Yellow
az provider register --namespace Microsoft.NetApp

Write-Host "`n  All resource providers and features registered." -ForegroundColor Green
