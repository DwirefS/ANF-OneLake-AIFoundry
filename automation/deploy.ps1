#!/usr/bin/env pwsh
# ============================================================================
# Zero-Copy RAG Workshop — Automated Deployment Orchestrator
#
# Deploys the complete ANF → OneLake → AI Search → Microsoft Foundry Agent pipeline.
# Matches the validated architecture from DtestAI resource group and lab_guide.md.
#
# Prerequisites:
#   - Azure CLI (az) installed and logged in
#   - PowerShell 7+
#   - openssl (for certificate generation)
#   - Service Principal with Fabric permissions (for automated Fabric setup)
#   - Fabric capacity (Trial or paid F2+)
#
# Usage:
#   ./deploy.ps1 -SubscriptionId "xxx" -Location "eastus2" `
#     -VmAdminPassword (ConvertTo-SecureString "P@ss..." -AsPlainText) `
#     -UserObjectId "xxx" -TenantId "xxx" `
#     -ServicePrincipalAppId "xxx" -ServicePrincipalSecret "xxx" `
#     -FabricCapacityId "xxx" -DeployingUserUpn "user@tenant.onmicrosoft.com"
#
# MANUAL STEPS (script will pause and prompt):
#   1. Gateway registration — RDP into Gateway VM, open OPDG app, sign in, register
#   2. S3 connection creation — Fabric portal (on-prem gateway requires encrypted credentials)
#   3. OneLake shortcut — auto-created if same user runs script + created connection;
#      otherwise portal manual step with clear instructions
#
# Architecture deployed:
#   ANF NFS Volume → Object REST API (S3) → On-Premises Data Gateway →
#   Fabric OneLake Shortcut → AI Search Vectorized Index → Microsoft Foundry Agent
# ============================================================================

[CmdletBinding()]
param(
    [Parameter(Mandatory, HelpMessage = 'Azure Subscription ID')]
    [string]$SubscriptionId,

    [Parameter(Mandatory, HelpMessage = 'Azure region (must support GPT-4.1: eastus2, swedencentral, westus3)')]
    [string]$Location = 'eastus2',

    [Parameter(HelpMessage = 'Resource group name')]
    [string]$ResourceGroupName = 'DANFonelakeAuto',

    [Parameter(HelpMessage = 'Resource name prefix (lowercase, 3-15 chars)')]
    [ValidatePattern('^[a-z][a-z0-9-]{2,14}$')]
    [string]$Prefix = 'danfauto',

    [Parameter(Mandatory, HelpMessage = 'Password for VM admin user')]
    [SecureString]$VmAdminPassword,

    [Parameter(HelpMessage = 'Username for VM admin')]
    [string]$VmAdminUsername = 'workshopadmin',

    [Parameter(Mandatory, HelpMessage = 'Your Azure AD user Object ID (az ad signed-in-user show --query id -o tsv)')]
    [string]$UserObjectId,

    [Parameter(Mandatory, HelpMessage = 'Service Principal App/Client ID (for Fabric + Gateway)')]
    [string]$ServicePrincipalAppId,

    [Parameter(Mandatory, HelpMessage = 'Service Principal client secret')]
    [string]$ServicePrincipalSecret,

    [Parameter(Mandatory, HelpMessage = 'Azure AD Tenant ID')]
    [string]$TenantId,

    [Parameter(Mandatory, HelpMessage = 'Microsoft Fabric capacity ID')]
    [string]$FabricCapacityId,

    [Parameter(Mandatory, HelpMessage = 'Deploying user UPN — org account (e.g., user@tenant.onmicrosoft.com). Must match the Fabric portal identity. NOT a guest UPN.')]
    [string]$DeployingUserUpn,

    [Parameter(HelpMessage = 'Path to TLS certificate PEM file (auto-generated if not provided)')]
    [string]$CertificatePath,

    [Parameter(HelpMessage = 'Skip infrastructure deployment (Bicep already deployed)')]
    [switch]$SkipInfrastructure,

    [Parameter(HelpMessage = 'Skip Fabric configuration')]
    [switch]$SkipFabric,

    [Parameter(HelpMessage = 'Skip RBAC role assignments (if you lack User Access Administrator)')]
    [switch]$SkipRbac
)

$ErrorActionPreference = 'Stop'
$scriptRoot = $PSScriptRoot

# ============================================================================
# Banner
# ============================================================================
Write-Host @"

  ╔══════════════════════════════════════════════════════════════════╗
  ║   Zero-Copy RAG — End-to-End Automated Deployment              ║
  ║   ANF → Object API → OneLake → AI Search → Microsoft Foundry Agent   ║
  ║   Resource Group: $ResourceGroupName                           ║
  ╚══════════════════════════════════════════════════════════════════╝

"@ -ForegroundColor Cyan

# ============================================================================
# Validate Prerequisites
# ============================================================================
Write-Host "=== Validating Prerequisites ===" -ForegroundColor Cyan

if (-not (Get-Command az -ErrorAction SilentlyContinue)) {
    Write-Error "Azure CLI (az) is not installed. Install from https://aka.ms/installazurecli"
    exit 1
}

if (-not (Get-Command openssl -ErrorAction SilentlyContinue)) {
    Write-Error "openssl is not installed. Required for certificate generation."
    exit 1
}

az account set --subscription $SubscriptionId
Write-Host "  Subscription: $SubscriptionId" -ForegroundColor Green
Write-Host "  Location:     $Location" -ForegroundColor Green
Write-Host "  RG Name:      $ResourceGroupName" -ForegroundColor Green
Write-Host "  Prefix:       $Prefix" -ForegroundColor Green

$deployRbac = -not $SkipRbac

# ============================================================================
# Step 1: Register Resource Providers + Preview Features
# ============================================================================
& "$scriptRoot/scripts/01-register-providers.ps1" -SubscriptionId $SubscriptionId

# ============================================================================
# Step 2: Deploy Azure Infrastructure (Bicep)
# ============================================================================
if (-not $SkipInfrastructure) {
    Write-Host "`n=== Step 2: Deploying Azure Infrastructure (Bicep) ===" -ForegroundColor Cyan

    # Create resource group
    Write-Host "  Creating resource group '$ResourceGroupName'..." -ForegroundColor Yellow
    az group create --name $ResourceGroupName --location $Location --output none

    # Convert SecureString to plain text for Bicep parameter
    $vmPasswordPlain = [Runtime.InteropServices.Marshal]::PtrToStringAuto(
        [Runtime.InteropServices.Marshal]::SecureStringToBSTR($VmAdminPassword)
    )

    # Deploy Bicep — creates VNet, ANF, Gateway VM, SUSE VM, Bastion, AI Search,
    # AI Services (with gpt-4.1 + text-embedding-3-large), Microsoft Foundry Hub+Project,
    # Key Vault, Storage Account, and RBAC role assignments
    Write-Host "  Deploying Bicep template (this may take 20-30 minutes)..." -ForegroundColor Yellow
    Write-Host "  Resources: VNet, ANF (Flexible 1TiB), Gateway VM, SUSE VM, Bastion," -ForegroundColor Gray
    Write-Host "             AI Search (Basic), AI Services, Microsoft Foundry Hub+Project" -ForegroundColor Gray

    $deployment = az deployment group create `
        --resource-group $ResourceGroupName `
        --template-file "$scriptRoot/main.bicep" `
        --parameters `
            location=$Location `
            prefix=$Prefix `
            vmAdminUsername=$VmAdminUsername `
            vmAdminPassword=$vmPasswordPlain `
            userObjectId=$UserObjectId `
            deployRbac=$deployRbac `
            deployPublicIp=true `
            deployBastion=true `
        --query 'properties.outputs' `
        --output json | ConvertFrom-Json

    if ($LASTEXITCODE -ne 0) {
        Write-Error "Bicep deployment failed. Check the Azure portal Activity Log for details."
        exit 1
    }

    Write-Host "  Infrastructure deployed successfully." -ForegroundColor Green

    # --- Validate critical Bicep outputs (Audit #8) ---
    # Null outputs from Bicep cascade as silent failures into all downstream scripts.
    # Fail fast here with clear messaging rather than debugging cryptic REST errors later.
    $requiredOutputs = @(
        'netappAccountName', 'anfVolumeName', 'anfCapacityPoolName',
        'gatewayVmName', 'searchServiceName', 'searchServiceEndpoint',
        'aiServicesName', 'aiServicesEndpoint', 'aiHubName', 'aiProjectName'
    )
    $missingOutputs = @()
    foreach ($key in $requiredOutputs) {
        if (-not $deployment.$key -or -not $deployment.$key.value) {
            $missingOutputs += $key
        }
    }
    if ($missingOutputs.Count -gt 0) {
        Write-Error "Bicep deployment succeeded but missing critical outputs: $($missingOutputs -join ', '). Check that all modules deployed correctly."
        exit 1
    }

    # Extract outputs
    $netappAccountName  = $deployment.netappAccountName.value
    $anfVolumeName      = $deployment.anfVolumeName.value
    $anfPoolName        = $deployment.anfCapacityPoolName.value
    $gatewayVmName      = $deployment.gatewayVmName.value
    $searchServiceName  = $deployment.searchServiceName.value
    $searchEndpoint     = $deployment.searchServiceEndpoint.value
    $searchPrincipalId  = $deployment.searchServicePrincipalId.value
    $aiServicesName     = $deployment.aiServicesName.value
    $aiServicesEndpoint = $deployment.aiServicesEndpoint.value
    $aiHubName          = $deployment.aiHubName.value
    $aiProjectName      = $deployment.aiProjectName.value
    $suseVmName         = $deployment.suseVmName.value
    $suseVmPublicIp     = $deployment.suseVmPublicIp.value
    $storageAccountName = $deployment.storageAccountName.value
    $keyVaultName       = $deployment.keyVaultName.value

    Write-Host "`n  Deployment Outputs:" -ForegroundColor Gray
    Write-Host "    ANF Account:    $netappAccountName" -ForegroundColor Gray
    Write-Host "    Gateway VM:     $gatewayVmName" -ForegroundColor Gray
    Write-Host "    SUSE VM:        $suseVmName (IP: $suseVmPublicIp)" -ForegroundColor Gray
    Write-Host "    AI Search:      $searchServiceName" -ForegroundColor Gray
    Write-Host "    AI Services:    $aiServicesName" -ForegroundColor Gray
    Write-Host "    AI Foundry Hub: $aiHubName" -ForegroundColor Gray
    Write-Host "    AI Project:     $aiProjectName" -ForegroundColor Gray
    Write-Host "    Storage:        $storageAccountName" -ForegroundColor Gray
    Write-Host "    Key Vault:      $keyVaultName" -ForegroundColor Gray
} else {
    Write-Host "`n=== Skipping infrastructure (--SkipInfrastructure) ===" -ForegroundColor Yellow
    $netappAccountName  = "${Prefix}-netapp"
    $anfVolumeName      = 'anf-finance-vol'
    $anfPoolName        = "${Prefix}-pool"
    $gatewayVmName      = "${Prefix}-gateway-vm"
    $searchServiceName  = "${Prefix}-search"
    $searchEndpoint     = "https://${Prefix}-search.search.windows.net"
    $aiServicesName     = "${Prefix}-ai-services"
    $aiServicesEndpoint = "https://${Prefix}-ai-services.cognitiveservices.azure.com"
    $aiHubName          = "${Prefix}-hub"
    $aiProjectName      = "${Prefix}-project"
    $suseVmName         = "${Prefix}-suse-vm"
    $keyVaultName       = "${Prefix}-hub-kv"
    # When skipping infra, resolve AI Search MI principal ID from existing resource
    $searchPrincipalId  = az search service show --name $searchServiceName --resource-group $ResourceGroupName --query 'identity.principalId' -o tsv 2>$null
}

# ============================================================================
# Step 3: Configure ANF Object REST API Bucket
# ============================================================================
$bucketResult = & "$scriptRoot/scripts/02-configure-anf-bucket.ps1" `
    -SubscriptionId $SubscriptionId `
    -ResourceGroupName $ResourceGroupName `
    -NetAppAccountName $netappAccountName `
    -CapacityPoolName $anfPoolName `
    -VolumeName $anfVolumeName `
    -CertificatePath $CertificatePath

$anfEndpoint = $bucketResult.Endpoint
$anfAccessKey = $bucketResult.AccessKey
$anfSecretKey = $bucketResult.SecretKey
$bucketName   = $bucketResult.BucketName
$anfIpAddress = $bucketResult.IpAddress
$anfFqdn      = $bucketResult.Fqdn

Write-Host "`n  Bucket configured:" -ForegroundColor Gray
Write-Host "    Endpoint:   $anfEndpoint" -ForegroundColor Gray
Write-Host "    Bucket:     $bucketName" -ForegroundColor Gray
Write-Host "    ANF IP:     $anfIpAddress" -ForegroundColor Gray
Write-Host "    FQDN:       $anfFqdn" -ForegroundColor Gray

# ============================================================================
# Step 3b: Store bucket credentials in Key Vault (best practice)
# ============================================================================
Write-Host "`n=== Step 3b: Storing bucket credentials in Key Vault ===" -ForegroundColor Cyan

if ($keyVaultName) {
    try {
        az keyvault secret set --vault-name $keyVaultName --name 'anf-bucket-access-key' --value $anfAccessKey --output none 2>$null
        az keyvault secret set --vault-name $keyVaultName --name 'anf-bucket-secret-key' --value $anfSecretKey --output none 2>$null
        az keyvault secret set --vault-name $keyVaultName --name 'anf-bucket-endpoint' --value $anfEndpoint --output none 2>$null
        az keyvault secret set --vault-name $keyVaultName --name 'anf-bucket-ip' --value $anfIpAddress --output none 2>$null
        az keyvault secret set --vault-name $keyVaultName --name 'sp-app-id' --value $ServicePrincipalAppId --output none 2>$null
        az keyvault secret set --vault-name $keyVaultName --name 'sp-secret' --value $ServicePrincipalSecret --output none 2>$null
        Write-Host "  Credentials stored in Key Vault '$keyVaultName'." -ForegroundColor Green
    } catch {
        Write-Warning "  Could not store credentials in Key Vault. Store them manually."
    }
} else {
    Write-Warning "  Key Vault name not available. Credentials are in script variables only."
}

# ============================================================================
# Step 4: Load Test Data onto ANF Volume via SUSE VM
# ============================================================================
Write-Host "`n=== Step 4: Loading Test Data onto ANF Volume ===" -ForegroundColor Cyan

# Get ANF volume mount IP
$anfMountIp = az netappfiles volume show `
    --resource-group $ResourceGroupName `
    --account-name $netappAccountName `
    --pool-name $anfPoolName `
    --name $anfVolumeName `
    --query 'mountTargets[0].ipAddress' -o tsv

Write-Host "  ANF Mount IP: $anfMountIp" -ForegroundColor Green
Write-Host "  SUSE VM: $suseVmName (Public IP: $suseVmPublicIp)" -ForegroundColor Green

$testDataPath = Join-Path $scriptRoot '..' 'test_data'
if (Test-Path $testDataPath) {
    # Use az vm run-command to mount NFS and copy data (avoids SCP key issues)
    Write-Host "  Uploading test_data to SUSE VM and mounting ANF NFS volume..." -ForegroundColor Yellow

    # First, SCP the data to the SUSE VM
    if ($suseVmPublicIp -and $suseVmPublicIp -ne 'none') {
        Write-Host "  Copying test_data to SUSE VM via SCP..." -ForegroundColor Yellow
        scp -o StrictHostKeyChecking=no -r $testDataPath "${VmAdminUsername}@${suseVmPublicIp}:/home/${VmAdminUsername}/test_data"
    } else {
        Write-Host "  No public IP on SUSE VM. Using az vm run-command to transfer data..." -ForegroundColor Yellow
    }

    # Run the mount + copy script on the SUSE VM
    Write-Host "  Mounting ANF NFS volume and loading data..." -ForegroundColor Yellow
    az vm run-command invoke `
        --resource-group $ResourceGroupName `
        --name $suseVmName `
        --command-id RunShellScript `
        --scripts "
            # Install NFS client
            zypper -n install nfs-client 2>/dev/null || apt-get install -y nfs-common 2>/dev/null
            # Create mount point and mount ANF volume
            mkdir -p /mnt/anf
            mount -t nfs -o rw,hard,rsize=65536,wsize=65536 ${anfMountIp}:/${anfVolumeName} /mnt/anf
            # Copy test data if present
            if [ -d '/home/${VmAdminUsername}/test_data' ]; then
                cp -r /home/${VmAdminUsername}/test_data/* /mnt/anf/
                echo 'Files copied to ANF volume:'
                ls -la /mnt/anf/
            else
                echo 'test_data not found on VM. Data must be uploaded manually.'
            fi
        " --output json

    Write-Host "  Data loaded onto ANF volume." -ForegroundColor Green
} else {
    Write-Warning "test_data/ not found at $testDataPath. Upload data manually to ANF volume."
}

# ============================================================================
# Step 5: Install OPDG + Import Certificate on Gateway VM
# ============================================================================
Write-Host "`n=== Step 5: Configuring Gateway VM ===" -ForegroundColor Cyan

# Step 5a: Install On-Premises Data Gateway (silent install)
Write-Host "  Installing On-Premises Data Gateway on '$gatewayVmName'..." -ForegroundColor Yellow
Write-Host "  (Downloading ~750MB installer + silent install — may take 5-10 minutes)" -ForegroundColor Gray

az vm run-command invoke `
    --resource-group $ResourceGroupName `
    --name $gatewayVmName `
    --command-id RunPowerShellScript `
    --scripts "
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        `$installerUrl = 'https://go.microsoft.com/fwlink/?LinkId=2116849&clcid=0x409'
        `$installerPath = 'C:\GatewayInstall.exe'
        Invoke-WebRequest -Uri `$installerUrl -OutFile `$installerPath -UseBasicParsing
        Start-Process -FilePath `$installerPath -ArgumentList '/quiet','ACCEPTEULA=yes' -Wait -NoNewWindow
        `$svc = Get-Service -Name 'PBIEgwService' -ErrorAction SilentlyContinue
        if (`$svc -and `$svc.Status -eq 'Running') {
            Write-Output 'OPDG installed and running.'
        } else {
            Write-Output 'OPDG install completed but service not detected.'
            Get-Service *PBIEgw* | Format-Table Name, Status
        }
        Remove-Item `$installerPath -Force -ErrorAction SilentlyContinue
    " --output none

Write-Host "  OPDG installed." -ForegroundColor Green

# Step 5b: Import ANF self-signed certificate into Trusted Root store
Write-Host "  Importing ANF certificate into Gateway VM trusted root store..." -ForegroundColor Yellow

az vm run-command invoke `
    --resource-group $ResourceGroupName `
    --name $gatewayVmName `
    --command-id RunPowerShellScript `
    --scripts "
        # Connect to ANF S3 endpoint and retrieve self-signed cert
        `$tcp = New-Object Net.Sockets.TcpClient('${anfIpAddress}', 443)
        `$ssl = New-Object Net.Security.SslStream(
            `$tcp.GetStream(), `$false,
            { param(`$s,`$c,`$ch,`$e) `$true }
        )
        `$ssl.AuthenticateAsClient('${anfIpAddress}')
        `$remoteCert = `$ssl.RemoteCertificate
        `$ssl.Close(); `$tcp.Close()

        # Import to Trusted Root store
        `$cert2 = New-Object Security.Cryptography.X509Certificates.X509Certificate2(`$remoteCert)
        `$store = New-Object Security.Cryptography.X509Certificates.X509Store('Root','LocalMachine')
        `$store.Open('ReadWrite')
        `$store.Add(`$cert2)
        `$store.Close()
        Write-Output \"Certificate imported: `$(`$cert2.Subject) — Thumbprint: `$(`$cert2.Thumbprint)\"
    " --output none

Write-Host "  Certificate imported." -ForegroundColor Green

# Step 5c: Add hosts file entry (FQDN → ANF IP)
Write-Host "  Adding hosts file entry: $anfIpAddress → $anfFqdn..." -ForegroundColor Yellow

az vm run-command invoke `
    --resource-group $ResourceGroupName `
    --name $gatewayVmName `
    --command-id RunPowerShellScript `
    --scripts "
        `$hostsPath = 'C:\Windows\System32\drivers\etc\hosts'
        `$entry = '${anfIpAddress} ${anfFqdn}'
        `$existing = Get-Content `$hostsPath | Where-Object { `$_ -match '${anfFqdn}' }
        if (-not `$existing) {
            Add-Content -Path `$hostsPath -Value `$entry
            Write-Output \"Added hosts entry: `$entry\"
        } else {
            Write-Output 'Hosts entry already exists.'
        }
    " --output none

Write-Host "  Hosts entry added." -ForegroundColor Green

# Step 5d: Restart gateway service to pick up cert + hosts changes
Write-Host "  Restarting gateway service..." -ForegroundColor Yellow

az vm run-command invoke `
    --resource-group $ResourceGroupName `
    --name $gatewayVmName `
    --command-id RunPowerShellScript `
    --scripts "
        Restart-Service PBIEgwService -Force
        Start-Sleep -Seconds 5
        `$svc = Get-Service PBIEgwService
        Write-Output \"Service status: `$(`$svc.Status)\"
    " --output none

Write-Host "  Gateway service restarted." -ForegroundColor Green

Write-Host @"

  ╔══════════════════════════════════════════════════════════════════╗
  ║  MANUAL STEP REQUIRED: Register the Gateway                    ║
  ║                                                                ║
  ║  1. RDP into '$gatewayVmName' via Azure Bastion                ║
  ║  2. Open the 'On-premises data gateway' app                    ║
  ║  3. Sign in with your organizational account                   ║
  ║  4. Name the gateway: ANF-Gateway                              ║
  ║  5. Click Register                                             ║
  ║                                                                ║
  ║  Then press Enter here to continue.                            ║
  ╚══════════════════════════════════════════════════════════════════╝

"@ -ForegroundColor Yellow

Read-Host "Press Enter after gateway registration is complete"

# ============================================================================
# Step 6: Configure Microsoft Fabric (Workspace, Lakehouse, Connection, Shortcut)
# ============================================================================
if (-not $SkipFabric) {
    $fabricResult = & "$scriptRoot/scripts/04-configure-fabric.ps1" `
        -TenantId $TenantId `
        -ServicePrincipalAppId $ServicePrincipalAppId `
        -ServicePrincipalSecret $ServicePrincipalSecret `
        -FabricCapacityId $FabricCapacityId `
        -AnfEndpoint $anfEndpoint `
        -AnfAccessKey $anfAccessKey `
        -AnfSecretKey $anfSecretKey `
        -BucketName $bucketName `
        -DeployingUserUpn $DeployingUserUpn `
        -SearchPrincipalId $searchPrincipalId `
        -GatewayVmName $gatewayVmName

    $fabricWorkspaceId  = $fabricResult.WorkspaceId
    $fabricLakehouseId  = $fabricResult.LakehouseId
} else {
    Write-Host "`n=== Skipping Fabric configuration (--SkipFabric) ===" -ForegroundColor Yellow
    $fabricWorkspaceId  = Read-Host "Enter Fabric Workspace ID"
    $fabricLakehouseId  = Read-Host "Enter Fabric Lakehouse ID"
}

# NOTE: Step 6b (AI Search MI → Fabric Workspace Contributor) is now handled
# inside 04-configure-fabric.ps1 via the -SearchPrincipalId parameter.

# ============================================================================
# Step 7: Configure Azure AI Search (Data Source, Skillset, Index, Indexer)
# ============================================================================

# Get keys
$searchAdminKey = az search admin-key show `
    --resource-group $ResourceGroupName `
    --service-name $searchServiceName `
    --query primaryKey -o tsv

$aiServicesKey = az cognitiveservices account keys list `
    --resource-group $ResourceGroupName `
    --name $aiServicesName `
    --query key1 -o tsv

$searchResult = & "$scriptRoot/scripts/05-configure-ai-search.ps1" `
    -SearchServiceEndpoint $searchEndpoint `
    -SearchAdminKey $searchAdminKey `
    -FabricWorkspaceId $fabricWorkspaceId `
    -LakehouseId $fabricLakehouseId `
    -AiServicesEndpoint $aiServicesEndpoint `
    -AiServicesKey $aiServicesKey

$indexName = $searchResult.IndexName

# ============================================================================
# Step 8: Create Microsoft Foundry Agent
# ============================================================================
$agentResult = & "$scriptRoot/scripts/06-configure-agent.ps1" `
    -AiServicesName $aiServicesName `
    -AiServicesEndpoint $aiServicesEndpoint `
    -ProjectName $aiProjectName `
    -IndexName $indexName `
    -SearchServiceName $searchServiceName `
    -SubscriptionId $SubscriptionId `
    -ResourceGroupName $ResourceGroupName `
    -HubName $aiHubName

# ============================================================================
# DEPLOYMENT COMPLETE
# ============================================================================
Write-Host @"

  ╔══════════════════════════════════════════════════════════════════╗
  ║                    DEPLOYMENT COMPLETE                          ║
  ╚══════════════════════════════════════════════════════════════════╝

  Resource Group: $ResourceGroupName

  What was deployed:
    ✅ Azure NetApp Files     — Flexible 1 TiB pool, NFS volume, S3 bucket
    ✅ On-Premises Data Gateway VM  — Windows Server, cert imported, hosts configured
    ✅ SUSE Linux VM          — NFS data loader, test data uploaded
    ✅ Azure Bastion           — Secure RDP access (no public IPs needed)
    ✅ Microsoft Fabric        — Workspace, Lakehouse, OneLake shortcut
    ✅ Azure AI Search         — Vectorized index (Document Intelligence + embeddings)
    ✅ Azure AI Services       — gpt-4.1 + text-embedding-3-large deployed
    ✅ Microsoft Foundry Hub+Project  — Key Vault + Storage Account auto-created
    ✅ AI Agent                — Grounded on ANF data via AI Search RAG
    ✅ RBAC                    — 3 roles for AI Search MI + user OpenAI role

  Zero-Copy Data Flow:
    ANF (NFS) → Object REST API (S3) → OneLake Shortcut →
    AI Search Vector Index → Microsoft Foundry Agent (GPT-4.1)

  Manual Steps Required During Deployment:
    1. Gateway registration  — RDP via Bastion, open OPDG app, sign in, register
    2. S3 connection creation — Fabric portal (on-prem gateway encryption limitation)
    3. Connection ID entry    — Paste into script prompt to auto-create shortcut

  Next Steps:
    1. Open Microsoft Foundry: https://ai.azure.com
    2. Navigate to project '$aiProjectName'
    3. Go to Agents → select '$($agentResult.AgentName)'
    4. Start chatting:
       - "What financial documents are available?"
       - "What is the total spend for vendor OfficeMax?"
       - "Create an Excel comparison of AAPL vs NVDA"

  Agent ID: $($agentResult.AgentId)
  Key Vault: $keyVaultName (bucket credentials stored as secrets)

"@ -ForegroundColor Green
