# ============================================================================
# Step 4: Configure Microsoft Fabric (Workspace, Lakehouse, Connection, Shortcut)
# Uses Fabric REST API v1
#
# AUTOMATION BOUNDARY (Lessons from 12+ deployment sessions):
#   AUTOMATED via this script:
#     - Workspace creation (SP token)
#     - Lakehouse creation (SP token)
#     - Workspace RBAC (add deploying user + AI Search MI as members)
#     - OneLake shortcut creation (user token, after manual connection step)
#
#   MANUAL STEPS (Fabric REST API limitation):
#     - Gateway registration (OPDG app GUI on the Gateway VM)
#     - S3-compatible connection creation (Fabric portal — requires
#       EncryptedCredentials for on-prem gateway, which the REST API
#       cannot generate without the gateway's RSA public key)
#
#   The script will PAUSE and display instructions for each manual step,
#   then resume automation once the user confirms completion.
# ============================================================================

[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$TenantId,
    [Parameter(Mandatory)][string]$ServicePrincipalAppId,
    [Parameter(Mandatory)][string]$ServicePrincipalSecret,
    [Parameter(Mandatory)][string]$FabricCapacityId,
    [Parameter(Mandatory)][string]$AnfEndpoint,
    [Parameter(Mandatory)][string]$AnfAccessKey,
    [Parameter(Mandatory)][string]$AnfSecretKey,
    [Parameter(Mandatory)][string]$BucketName,

    # The deploying user's UPN (e.g., dsharma@anfcsateam.onmicrosoft.com)
    # Used to add them as workspace Admin so they can create the connection
    # in the Fabric portal and the script can create shortcuts on their behalf.
    [Parameter(Mandatory, HelpMessage = 'Deploying user UPN (org account, not guest)')]
    [string]$DeployingUserUpn,

    # AI Search managed identity principal ID (for Fabric workspace Contributor role)
    [Parameter(HelpMessage = 'AI Search service managed identity principal ID')]
    [string]$SearchPrincipalId,

    [string]$WorkspaceName = 'Financial_RAG_Workshop',
    [string]$LakehouseName = 'FinDataLake',
    [string]$ShortcutName  = 'anf_finance_data',
    [string]$ConnectionDisplayName = 'ANF-S3-Workshop',

    # Gateway VM name (for displaying instructions)
    [string]$GatewayVmName = 'ragworkshop-gateway-vm'
)

$ErrorActionPreference = 'Stop'

Write-Host "`n=== Step 4: Configuring Microsoft Fabric ===" -ForegroundColor Cyan

# ============================================================================
# 4.0  Acquire Service Principal token for Fabric API
# ============================================================================
Write-Host "  Acquiring SP token for Fabric API..." -ForegroundColor Yellow

$tokenBody = @{
    grant_type    = 'client_credentials'
    client_id     = $ServicePrincipalAppId
    client_secret = $ServicePrincipalSecret
    scope         = 'https://api.fabric.microsoft.com/.default'
}

try {
    $tokenResponse = Invoke-RestMethod `
        -Uri "https://login.microsoftonline.com/$TenantId/oauth2/v2.0/token" `
        -Method Post -Body $tokenBody -ContentType 'application/x-www-form-urlencoded'
    $spFabricToken = $tokenResponse.access_token
    Write-Host "  SP token acquired." -ForegroundColor Green
} catch {
    Write-Error "Failed to acquire Fabric SP token. Verify SP credentials and Fabric API permissions: $($_.Exception.Message)"
    throw
}

$spHeaders = @{
    'Authorization' = "Bearer $spFabricToken"
    'Content-Type'  = 'application/json'
}

$fabricBaseUrl = 'https://api.fabric.microsoft.com/v1'

# ============================================================================
# 4.1  Create Workspace
# ============================================================================
Write-Host "  Creating Fabric workspace '$WorkspaceName'..." -ForegroundColor Yellow

$workspaceBody = @{
    displayName = $WorkspaceName
    capacityId  = $FabricCapacityId
} | ConvertTo-Json

try {
    $workspace = Invoke-RestMethod -Uri "$fabricBaseUrl/workspaces" `
        -Method Post -Headers $spHeaders -Body $workspaceBody
    $workspaceId = $workspace.id
    Write-Host "  Workspace created: $workspaceId" -ForegroundColor Green
} catch {
    if ($_.Exception.Response.StatusCode -eq 409) {
        Write-Host "  Workspace already exists. Fetching ID..." -ForegroundColor Yellow
        $workspaces = Invoke-RestMethod -Uri "$fabricBaseUrl/workspaces" -Headers $spHeaders
        $workspaceId = ($workspaces.value | Where-Object { $_.displayName -eq $WorkspaceName }).id
        if (-not $workspaceId) {
            Write-Error "Workspace '$WorkspaceName' exists but could not resolve ID. Check SP permissions."
            throw
        }
        Write-Host "  Found workspace: $workspaceId" -ForegroundColor Green
    } else {
        throw
    }
}

# ============================================================================
# 4.2  Add deploying user as Workspace Admin
#      CRITICAL: Use the org user OID (not guest user OID).
#      Guest users (e.g., user@external.com invited to the tenant) have a
#      different OID than the home-tenant user (user@tenant.onmicrosoft.com).
#      The Fabric portal is authenticated as the org user, so we must add
#      THAT identity as Admin.
# ============================================================================
Write-Host "  Resolving deploying user OID for '$DeployingUserUpn'..." -ForegroundColor Yellow

$deployingUserOid = az ad user show --id $DeployingUserUpn --query id -o tsv 2>$null
if (-not $deployingUserOid) {
    Write-Error "Cannot resolve OID for '$DeployingUserUpn'. Ensure the UPN is the org account (not guest)."
    throw "User OID resolution failed"
}
Write-Host "  User OID: $deployingUserOid" -ForegroundColor Green

Write-Host "  Adding '$DeployingUserUpn' as Workspace Admin..." -ForegroundColor Yellow

$roleBody = @{
    principal = @{ id = $deployingUserOid; type = 'User' }
    role      = 'Admin'
} | ConvertTo-Json

try {
    Invoke-RestMethod -Uri "$fabricBaseUrl/workspaces/$workspaceId/roleAssignments" `
        -Method Post -Headers $spHeaders -Body $roleBody | Out-Null
    Write-Host "  User added as Workspace Admin." -ForegroundColor Green
} catch {
    if ($_.Exception.Response.StatusCode -eq 409) {
        Write-Host "  User already has Admin role." -ForegroundColor Green
    } else {
        Write-Warning "  Could not add user as Admin: $($_.Exception.Message)"
        Write-Host "  Add manually: Fabric portal → Workspace → Manage access → Add '$DeployingUserUpn' as Admin" -ForegroundColor Yellow
    }
}

# ============================================================================
# 4.2b  Add AI Search Managed Identity as Workspace Contributor
#       (Required for the OneLake indexer to read shortcut data)
# ============================================================================
if ($SearchPrincipalId) {
    Write-Host "  Adding AI Search MI as Workspace Contributor..." -ForegroundColor Yellow

    $searchRoleBody = @{
        principal = @{ id = $SearchPrincipalId; type = 'ServicePrincipal' }
        role      = 'Contributor'
    } | ConvertTo-Json

    try {
        Invoke-RestMethod -Uri "$fabricBaseUrl/workspaces/$workspaceId/roleAssignments" `
            -Method Post -Headers $spHeaders -Body $searchRoleBody | Out-Null
        Write-Host "  AI Search MI added as Contributor." -ForegroundColor Green
    } catch {
        if ($_.Exception.Response.StatusCode -eq 409) {
            Write-Host "  AI Search MI already has Contributor role." -ForegroundColor Green
        } else {
            Write-Warning "  Could not add AI Search MI: $($_.Exception.Message)"
            Write-Host "  Add manually: Fabric portal → Workspace → Manage access → Add AI Search MI as Contributor" -ForegroundColor Yellow
        }
    }
}

# ============================================================================
# 4.3  Create Lakehouse
# ============================================================================
Write-Host "  Creating Lakehouse '$LakehouseName'..." -ForegroundColor Yellow

$lakehouseBody = @{ displayName = $LakehouseName } | ConvertTo-Json

try {
    $lakehouse = Invoke-RestMethod -Uri "$fabricBaseUrl/workspaces/$workspaceId/lakehouses" `
        -Method Post -Headers $spHeaders -Body $lakehouseBody
    if ($lakehouse.id) {
        $lakehouseId = $lakehouse.id
    } else {
        # Async creation — poll for it
        Start-Sleep -Seconds 15
        $lakehouses = Invoke-RestMethod -Uri "$fabricBaseUrl/workspaces/$workspaceId/lakehouses" -Headers $spHeaders
        $lakehouseId = ($lakehouses.value | Where-Object { $_.displayName -eq $LakehouseName }).id
    }
    Write-Host "  Lakehouse created: $lakehouseId" -ForegroundColor Green
} catch {
    if ($_.Exception.Response.StatusCode -eq 409) {
        Write-Host "  Lakehouse already exists. Fetching ID..." -ForegroundColor Yellow
        $lakehouses = Invoke-RestMethod -Uri "$fabricBaseUrl/workspaces/$workspaceId/lakehouses" -Headers $spHeaders
        $lakehouseId = ($lakehouses.value | Where-Object { $_.displayName -eq $LakehouseName }).id
        Write-Host "  Found lakehouse: $lakehouseId" -ForegroundColor Green
    } else {
        throw
    }
}

if (-not $lakehouseId) {
    Write-Error "Lakehouse creation failed — no ID returned."
    throw
}

# ============================================================================
# 4.4  MANUAL STEP: Create S3-Compatible Connection via Fabric Portal
#
#      WHY THIS CANNOT BE AUTOMATED:
#      The Fabric REST API requires an 'EncryptedCredentials' field for
#      on-premises gateway connections. This field must be RSA-encrypted
#      using the gateway cluster's public key. The portal handles this
#      transparently, but the REST API provides no endpoint to fetch the
#      gateway's public key or perform the encryption. Microsoft's own
#      documentation acknowledges this limitation for on-prem gateways.
#
#      The '/v1/gateways' endpoint also returns 0 gateways for guest
#      users, making gateway discovery unreliable in cross-tenant setups.
# ============================================================================

Write-Host @"

  ╔══════════════════════════════════════════════════════════════════════╗
  ║  MANUAL STEP: Create S3-Compatible Connection in Fabric Portal     ║
  ║                                                                    ║
  ║  1. Open https://app.fabric.microsoft.com                          ║
  ║  2. Sign in as: $DeployingUserUpn                                  ║
  ║  3. Navigate to workspace '$WorkspaceName'                         ║
  ║  4. Click Settings (gear) → Manage connections and gateways        ║
  ║     OR go to: https://app.fabric.microsoft.com/connections         ║
  ║  5. Click '+ New connection'                                       ║
  ║  6. Select 'On-premises' tab                                       ║
  ║  7. Configure:                                                     ║
  ║     • Connection name : $ConnectionDisplayName                     ║
  ║     • Connection type : Amazon S3 Compatible                       ║
  ║     • Gateway cluster : (select your registered gateway)           ║
  ║     • URL             : $AnfEndpoint                               ║
  ║     • Access Key ID   : $AnfAccessKey                              ║
  ║     • Secret Access Key: (stored in Key Vault or from deploy)      ║
  ║  8. Click 'Create'                                                 ║
  ║  9. Copy the Connection ID from the URL or connection details      ║
  ║                                                                    ║
  ║  WHY: On-prem gateway connections require RSA-encrypted            ║
  ║  credentials that only the Fabric portal can generate.             ║
  ╚══════════════════════════════════════════════════════════════════════╝

"@ -ForegroundColor Yellow

Write-Host "  ANF Secret Access Key: $AnfSecretKey" -ForegroundColor Gray
Write-Host ""

$connectionId = Read-Host "  Enter the Connection ID after creating it in the portal (or press Enter to skip shortcut)"

if ([string]::IsNullOrWhiteSpace($connectionId)) {
    Write-Warning "  No Connection ID provided. Skipping shortcut creation."
    Write-Host "  Create the shortcut manually later in the Lakehouse → Files → New shortcut" -ForegroundColor Yellow

    return @{
        WorkspaceId  = $workspaceId
        LakehouseId  = $lakehouseId
        ConnectionId = $null
        GatewayId    = $null
    }
}

$connectionId = $connectionId.Trim()
Write-Host "  Using Connection ID: $connectionId" -ForegroundColor Green

# ============================================================================
# 4.5  Create OneLake Shortcut
#      The shortcut MUST be created by a user who has access to both
#      the workspace (Admin/Contributor) AND the connection.
#      Since the deploying user created the connection in the portal,
#      we use their delegated user token here.
# ============================================================================
Write-Host "  Creating OneLake shortcut '$ShortcutName'..." -ForegroundColor Yellow

# Acquire user-delegated Fabric token (Cloud Shell user must be workspace Admin)
$userFabricToken = az account get-access-token --resource "https://api.fabric.microsoft.com" --query accessToken -o tsv
$userHeaders = @{
    'Authorization' = "Bearer $userFabricToken"
    'Content-Type'  = 'application/json'
}

$shortcutBody = @{
    path   = 'Files'
    name   = $ShortcutName
    target = @{
        s3Compatible = @{
            connectionId = $connectionId
            location     = $AnfEndpoint
            bucket       = $BucketName
            subpath      = '/'
        }
    }
} | ConvertTo-Json -Depth 10

try {
    $shortcut = Invoke-RestMethod `
        -Uri "$fabricBaseUrl/workspaces/$workspaceId/items/$lakehouseId/shortcuts" `
        -Method Post -Headers $userHeaders -Body $shortcutBody
    Write-Host "  Shortcut '$ShortcutName' created successfully!" -ForegroundColor Green
} catch {
    $errDetails = $_.ErrorDetails.Message
    if ($_.Exception.Response.StatusCode -eq 409) {
        Write-Host "  Shortcut '$ShortcutName' already exists." -ForegroundColor Green
    } elseif ($errDetails -match 'InsufficientPrivileges|Forbidden|inaccessible') {
        # Connection access issue — the Cloud Shell user doesn't own the connection
        Write-Warning "  Shortcut creation failed: caller lacks access to connection '$connectionId'."
        Write-Host @"

  ╔══════════════════════════════════════════════════════════════════════╗
  ║  MANUAL STEP: Create OneLake Shortcut in Fabric Portal             ║
  ║                                                                    ║
  ║  The connection was created by a different user than the one        ║
  ║  running this script. Create the shortcut manually:                ║
  ║                                                                    ║
  ║  1. Open the Lakehouse in Fabric portal                            ║
  ║  2. Right-click 'Files' → 'New shortcut'                          ║
  ║  3. Select 'Amazon S3 Compatible'                                  ║
  ║  4. Choose existing connection: $ConnectionDisplayName             ║
  ║  5. Bucket: $BucketName                                            ║
  ║  6. Shortcut name: $ShortcutName                                   ║
  ║  7. Click 'Create'                                                 ║
  ╚══════════════════════════════════════════════════════════════════════╝

"@ -ForegroundColor Yellow
        Read-Host "  Press Enter after creating the shortcut in the portal"
    } else {
        Write-Error "Shortcut creation failed: $($_.Exception.Message)`n$errDetails"
        throw
    }
}

# ============================================================================
# Return values for downstream scripts
# ============================================================================
Write-Host "`n  Fabric configuration complete." -ForegroundColor Green
Write-Host "    Workspace:  $workspaceId" -ForegroundColor Gray
Write-Host "    Lakehouse:  $lakehouseId" -ForegroundColor Gray
Write-Host "    Connection: $connectionId" -ForegroundColor Gray
Write-Host "    Shortcut:   $ShortcutName" -ForegroundColor Gray

return @{
    WorkspaceId  = $workspaceId
    LakehouseId  = $lakehouseId
    ConnectionId = $connectionId
    GatewayId    = $null  # Not discoverable via API for guest users
}
