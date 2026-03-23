// ============================================================================
// Azure NetApp Files Module
// Creates NetApp account, capacity pool, and NFS volume
// ============================================================================

@description('Azure region')
param location string

@description('Resource name prefix')
param prefix string

@description('ANF delegated subnet resource ID')
param anfSubnetId string

@description('Capacity pool size in TiB (minimum 1 for Flexible, minimum 2 for Standard)')
@minValue(1)
param poolSizeTiB int = 1

@description('Volume quota in GiB')
param volumeQuotaGiB int = 100

// --- NetApp Account ---
resource netappAccount 'Microsoft.NetApp/netAppAccounts@2024-07-01' = {
  name: '${prefix}-netapp'
  location: location
  properties: {}
}

// --- Capacity Pool ---
resource capacityPool 'Microsoft.NetApp/netAppAccounts/capacityPools@2024-07-01' = {
  parent: netappAccount
  name: '${prefix}-pool'
  location: location
  properties: {
    serviceLevel: 'Flexible'
    size: poolSizeTiB * 1099511627776 // Convert TiB to bytes
    qosType: 'Manual'
  }
}

// --- NFS Volume ---
resource volume 'Microsoft.NetApp/netAppAccounts/capacityPools/volumes@2024-07-01' = {
  parent: capacityPool
  name: 'anf-finance-vol'
  location: location
  properties: {
    creationToken: 'anf-finance-vol'
    serviceLevel: 'Flexible'
    subnetId: anfSubnetId
    throughputMibps: 128
    usageThreshold: volumeQuotaGiB * 1073741824 // Convert GiB to bytes
    // ADDED: Lab Lesson 11 — Object REST API requires Standard network features (Basic causes silent bucket creation failures)
    // ORIGINAL: networkFeatures not specified (defaults to 'Basic')
    networkFeatures: 'Standard'
    protocolTypes: [
      'NFSv3'
    ]
    exportPolicy: {
      rules: [
        {
          ruleIndex: 1
          allowedClients: '0.0.0.0/0'
          unixReadOnly: false
          unixReadWrite: true
          nfsv3: true
          nfsv41: false
        }
      ]
    }
  }
}

output netappAccountName string = netappAccount.name
output netappAccountId string = netappAccount.id
output capacityPoolName string = capacityPool.name
output volumeName string = volume.name
output volumeId string = volume.id
