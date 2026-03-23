// ============================================================================
// SUSE Linux VM Module
// Creates a SUSE Enterprise Linux VM for NFS data loading
// - Mounts ANF NFS volume
// - Receives test_data via SCP from Cloud Shell
// - Copies files to ANF volume
// ============================================================================

@description('Azure region')
param location string

@description('Resource name prefix')
param prefix string

@description('Subnet ID for the VM NIC (same VNet as ANF)')
param subnetId string

@description('VM admin username')
param adminUsername string

@description('VM admin password')
@secure()
param adminPassword string

@description('VM size — 4 vCPU for data loading performance')
param vmSize string = 'Standard_D4s_v3'

@description('Deploy public IP for SCP access from Cloud Shell (set false if using Bastion)')
param deployPublicIp bool = true

// --- Public IP (conditional) ---
resource publicIp 'Microsoft.Network/publicIPAddresses@2024-05-01' = if (deployPublicIp) {
  name: '${prefix}-suse-pip'
  location: location
  sku: {
    name: 'Standard'
  }
  properties: {
    publicIPAllocationMethod: 'Static'
  }
}

// --- NIC ---
resource nic 'Microsoft.Network/networkInterfaces@2024-05-01' = {
  name: '${prefix}-suse-nic'
  location: location
  properties: {
    ipConfigurations: [
      {
        name: 'ipconfig1'
        properties: {
          subnet: {
            id: subnetId
          }
          publicIPAddress: deployPublicIp ? {
            id: publicIp.id
          } : null
          privateIPAllocationMethod: 'Dynamic'
        }
      }
    ]
  }
}

// Short computer name (NETBIOS ≤15 chars)
var computerName = take('${prefix}suse', 15)

// --- SUSE Enterprise Linux VM ---
resource vm 'Microsoft.Compute/virtualMachines@2024-07-01' = {
  name: '${prefix}-suse-vm'
  location: location
  properties: {
    hardwareProfile: {
      vmSize: vmSize
    }
    osProfile: {
      computerName: computerName
      adminUsername: adminUsername
      adminPassword: adminPassword
      linuxConfiguration: {
        disablePasswordAuthentication: false
      }
    }
    storageProfile: {
      imageReference: {
        publisher: 'SUSE'
        offer: 'sles-15-sp5'
        sku: 'gen2'
        version: 'latest'
      }
      osDisk: {
        createOption: 'FromImage'
        managedDisk: {
          storageAccountType: 'StandardSSD_LRS'
        }
      }
    }
    networkProfile: {
      networkInterfaces: [
        {
          id: nic.id
        }
      ]
    }
  }
}

output vmName string = vm.name
output vmId string = vm.id
output vmPublicIp string = deployPublicIp ? publicIp.properties.ipAddress : 'none'
output vmPrivateIp string = nic.properties.ipConfigurations[0].properties.privateIPAddress
