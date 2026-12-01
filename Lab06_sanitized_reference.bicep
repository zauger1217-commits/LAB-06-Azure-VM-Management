// Sanitized Azure resource-group export for GitHub documentation.
// REFERENCE ONLY: This exported template has not been deployment-tested.
// Some referenced resources (including the original data disk) are not defined
// here; review/rework dependencies before attempting redeployment.

@description('CIDR allowed to reach SSH, e.g. 203.0.113.10/32. Do not use 0.0.0.0/0.')
param allowedSshSourceCidr string

@description('Your own SSH public key (never a private key).')
param adminSshPublicKey string

@description('Email address for Azure auto-shutdown notification.')
param shutdownNotificationEmail string

param sshPublicKeys_az104_linux_key_name string = 'az104-linux-key'
param virtualNetworks_vnet_az104_lab_name string = 'vnet-az104-lab'
param availabilitySets_avset_az104_lab_name string = 'avset-az104-lab'
param virtualMachines_vm_az104_linux01_name string = 'vm-az104-linux01'
param disks_disk_az104_linux_restored01_name string = 'disk-az104-linux-restored01'
param snapshots_snap_az104_linux_data01_name string = 'snap-az104-linux-data01'
param networkInterfaces_vm_az104_linux01830_name string = 'vm-az104-linux01830'
param networkSecurityGroups_nsg_az104_linux_name string = 'nsg-az104-linux'
param publicIPAddresses_vm_az104_linux01_ip_name string = 'vm-az104-linux01-ip'
param schedules_shutdown_computevm_vm_az104_linux01_name string = 'shutdown-computevm-vm-az104-linux01'

resource availabilitySets_avset_az104_lab_name_resource 'Microsoft.Compute/availabilitySets@2026-04-01' = {
  name: availabilitySets_avset_az104_lab_name
  location: 'eastus2'
  sku: {
    name: 'Aligned'
  }
  properties: {
    platformUpdateDomainCount: 5
    platformFaultDomainCount: 2
    virtualMachines: []
  }
}

resource snapshots_snap_az104_linux_data01_name_resource 'Microsoft.Compute/snapshots@2026-03-02' = {
  name: snapshots_snap_az104_linux_data01_name
  location: 'eastus2'
  sku: {
    name: 'Standard_ZRS'
    tier: 'Standard'
  }
  properties: {
    creationData: {
      createOption: 'Copy'
      sourceResourceId: resourceId('Microsoft.Compute/disks', 'disk-az104-linux-data01')
    }
    diskSizeGB: 4
    encryption: {
      type: 'EncryptionAtRestWithPlatformKey'
    }
    incremental: true
    networkAccessPolicy: 'AllowAll'
    publicNetworkAccess: 'Enabled'
    dataAccessAuthMode: 'None'
  }
}

resource sshPublicKeys_az104_linux_key_name_resource 'Microsoft.Compute/sshPublicKeys@2026-04-01' = {
  name: sshPublicKeys_az104_linux_key_name
  location: 'eastus2'
  properties: {
    publicKey: adminSshPublicKey
  }
}

resource networkSecurityGroups_nsg_az104_linux_name_resource 'Microsoft.Network/networkSecurityGroups@2025-09-01' = {
  name: networkSecurityGroups_nsg_az104_linux_name
  location: 'eastus2'
  tags: {
    Environment: 'Lab'
    Project: 'AZ104-Compute'
  }
  properties: {
    securityRules: [
      {
        name: 'Allow-SSH-MyIP'
        id: networkSecurityGroups_nsg_az104_linux_name_Allow_SSH_MyIP.id
        properties: {
          sourcePortRange: '*'
          destinationPortRange: '22'
          sourceAddressPrefix: allowedSshSourceCidr
          destinationAddressPrefix: '*'
          priority: 100
          protocol: 'TCP'
          access: 'Allow'
          direction: 'Inbound'
          sourcePortRanges: []
          destinationPortRanges: []
          sourceAddressPrefixes: []
          destinationAddressPrefixes: []
        }
      }
    ]
  }
}

resource publicIPAddresses_vm_az104_linux01_ip_name_resource 'Microsoft.Network/publicIPAddresses@2025-09-01' = {
  name: publicIPAddresses_vm_az104_linux01_ip_name
  location: 'eastus2'
  tags: {
    Environment: 'Lab'
    Project: 'AZ104-Compute'
  }
  sku: {
    name: 'Standard'
    tier: 'Regional'
  }
  properties: {
    publicIPAddressVersion: 'IPv4'
    publicIPAllocationMethod: 'Static'
    idleTimeoutInMinutes: 4
    ipTags: []
    ddosSettings: {
      protectionMode: 'VirtualNetworkInherited'
    }
  }
}

resource virtualNetworks_vnet_az104_lab_name_resource 'Microsoft.Network/virtualNetworks@2025-09-01' = {
  name: virtualNetworks_vnet_az104_lab_name
  location: 'eastus2'
  properties: {
    addressSpace: {
      addressPrefixes: [
        '10.10.0.0/16'
      ]
    }
    encryption: {
      enabled: false
      enforcement: 'AllowUnencrypted'
    }
    privateEndpointVNetPolicies: 'Disabled'
    subnets: [
      {
        name: 'snet-servers'
        id: virtualNetworks_vnet_az104_lab_name_snet_servers.id
        properties: {
          addressPrefixes: [
            '10.10.1.0/24'
          ]
          delegations: []
          privateEndpointNetworkPolicies: 'Disabled'
          privateLinkServiceNetworkPolicies: 'Enabled'
          defaultOutboundAccess: false
        }
      }
      {
        name: 'snet-management'
        id: virtualNetworks_vnet_az104_lab_name_snet_management.id
        properties: {
          addressPrefixes: [
            '10.10.2.0/24'
          ]
          delegations: []
          privateEndpointNetworkPolicies: 'Disabled'
          privateLinkServiceNetworkPolicies: 'Enabled'
          defaultOutboundAccess: false
        }
      }
    ]
    virtualNetworkPeerings: []
    enableDdosProtection: false
  }
}

resource disks_disk_az104_linux_restored01_name_resource 'Microsoft.Compute/disks@2026-03-02' = {
  name: disks_disk_az104_linux_restored01_name
  location: 'eastus2'
  sku: {
    name: 'StandardSSD_LRS'
    tier: 'Standard'
  }
  properties: {
    creationData: {
      createOption: 'Copy'
      sourceResourceId: snapshots_snap_az104_linux_data01_name_resource.id
    }
    diskSizeGB: 4
    diskIOPSReadWrite: 500
    diskMBpsReadWrite: 100
    encryption: {
      type: 'EncryptionAtRestWithPlatformKey'
    }
    networkAccessPolicy: 'AllowAll'
    publicNetworkAccess: 'Enabled'
    dataAccessAuthMode: 'None'
  }
}

resource virtualMachines_vm_az104_linux01_name_resource 'Microsoft.Compute/virtualMachines@2026-04-01' = {
  name: virtualMachines_vm_az104_linux01_name
  location: 'eastus2'
  tags: {
    Environment: 'Lab'
    Project: 'AZ104-Compute'
  }
  properties: {
    hardwareProfile: {
      vmSize: 'Standard_D4s_v3'
    }
    additionalCapabilities: {
      hibernationEnabled: false
    }
    storageProfile: {
      imageReference: {
        publisher: 'canonical'
        offer: 'ubuntu-24_04-lts'
        sku: 'server'
        version: 'latest'
      }
      osDisk: {
        osType: 'Linux'
        name: '${virtualMachines_vm_az104_linux01_name}_OsDisk_1_b3400bb4f9aa456397607f12be1b2b7a'
        createOption: 'FromImage'
        caching: 'ReadWrite'
        managedDisk: {
          id: resourceId(
            'Microsoft.Compute/disks',
            '${virtualMachines_vm_az104_linux01_name}_OsDisk_1_b3400bb4f9aa456397607f12be1b2b7a'
          )
        }
        deleteOption: 'Delete'
      }
      dataDisks: [
        {
          lun: 0
          name: 'disk-az104-linux-data01'
          createOption: 'Attach'
          caching: 'None'
          writeAcceleratorEnabled: false
          managedDisk: {
            id: resourceId('Microsoft.Compute/disks', 'disk-az104-linux-data01')
          }
          deleteOption: 'Detach'
          toBeDetached: false
        }
      ]
      diskControllerType: 'SCSI'
    }
    osProfile: {
      computerName: virtualMachines_vm_az104_linux01_name
      linuxConfiguration: {
        disablePasswordAuthentication: true
        ssh: {
          publicKeys: [
            {
              path: '/home/azureadmin/.ssh/authorized_keys'
              keyData: adminSshPublicKey
            }
          ]
        }
        provisionVMAgent: true
        patchSettings: {
          patchMode: 'ImageDefault'
          assessmentMode: 'ImageDefault'
        }
        enableVMAgentPlatformUpdates: true
      }
      secrets: []
      allowExtensionOperations: true
      requireGuestProvisionSignal: true
      adminUsername: 'azureadmin'
    }
    securityProfile: {
      encryptionAtHost: true
      securityType: 'Standard'
    }
    networkProfile: {
      networkInterfaces: [
        {
          id: networkInterfaces_vm_az104_linux01830_name_resource.id
          properties: {
            deleteOption: 'Delete'
          }
        }
      ]
    }
    diagnosticsProfile: {
      bootDiagnostics: {
        enabled: true
      }
    }
  }
}

resource schedules_shutdown_computevm_vm_az104_linux01_name_resource 'microsoft.devtestlab/schedules@2018-09-15' = {
  name: schedules_shutdown_computevm_vm_az104_linux01_name
  location: 'eastus2'
  tags: {
    Environment: 'Lab'
    Project: 'AZ104-Compute'
  }
  properties: {
    status: 'Enabled'
    taskType: 'ComputeVmShutdownTask'
    dailyRecurrence: {
      time: '2330'
    }
    timeZoneId: 'Eastern Standard Time'
    notificationSettings: {
      status: 'Enabled'
      timeInMinutes: 30
      emailRecipient: shutdownNotificationEmail
      notificationLocale: 'en'
    }
    targetResourceId: virtualMachines_vm_az104_linux01_name_resource.id
  }
}

resource networkSecurityGroups_nsg_az104_linux_name_Allow_SSH_MyIP 'Microsoft.Network/networkSecurityGroups/securityRules@2025-09-01' = {
  name: '${networkSecurityGroups_nsg_az104_linux_name}/Allow-SSH-MyIP'
  properties: {
    sourcePortRange: '*'
    destinationPortRange: '22'
    sourceAddressPrefix: allowedSshSourceCidr
    destinationAddressPrefix: '*'
    priority: 100
    protocol: 'TCP'
    access: 'Allow'
    direction: 'Inbound'
    sourcePortRanges: []
    destinationPortRanges: []
    sourceAddressPrefixes: []
    destinationAddressPrefixes: []
  }
  dependsOn: [
    networkSecurityGroups_nsg_az104_linux_name_resource
  ]
}

resource virtualNetworks_vnet_az104_lab_name_snet_management 'Microsoft.Network/virtualNetworks/subnets@2025-09-01' = {
  name: '${virtualNetworks_vnet_az104_lab_name}/snet-management'
  properties: {
    addressPrefixes: [
      '10.10.2.0/24'
    ]
    delegations: []
    privateEndpointNetworkPolicies: 'Disabled'
    privateLinkServiceNetworkPolicies: 'Enabled'
    defaultOutboundAccess: false
  }
  dependsOn: [
    virtualNetworks_vnet_az104_lab_name_resource
  ]
}

resource virtualNetworks_vnet_az104_lab_name_snet_servers 'Microsoft.Network/virtualNetworks/subnets@2025-09-01' = {
  name: '${virtualNetworks_vnet_az104_lab_name}/snet-servers'
  properties: {
    addressPrefixes: [
      '10.10.1.0/24'
    ]
    delegations: []
    privateEndpointNetworkPolicies: 'Disabled'
    privateLinkServiceNetworkPolicies: 'Enabled'
    defaultOutboundAccess: false
  }
  dependsOn: [
    virtualNetworks_vnet_az104_lab_name_resource
  ]
}

resource networkInterfaces_vm_az104_linux01830_name_resource 'Microsoft.Network/networkInterfaces@2025-09-01' = {
  name: networkInterfaces_vm_az104_linux01830_name
  location: 'eastus2'
  tags: {
    Environment: 'Lab'
    Project: 'AZ104-Compute'
  }
  kind: 'Regular'
  properties: {
    ipConfigurations: [
      {
        name: 'ipconfig1'
        id: '${networkInterfaces_vm_az104_linux01830_name_resource.id}/ipConfigurations/ipconfig1'
        properties: {
          privateIPAllocationMethod: 'Dynamic'
          publicIPAddress: {
            id: publicIPAddresses_vm_az104_linux01_ip_name_resource.id
            properties: {
              deleteOption: 'Detach'
            }
          }
          subnet: {
            id: virtualNetworks_vnet_az104_lab_name_snet_servers.id
          }
          primary: true
          privateIPAddressVersion: 'IPv4'
        }
      }
    ]
    dnsSettings: {
      dnsServers: []
    }
    enableAcceleratedNetworking: false
    enableIPForwarding: false
    disableTcpStateTracking: false
    networkSecurityGroup: {
      id: networkSecurityGroups_nsg_az104_linux_name_resource.id
    }
    nicType: 'Standard'
    auxiliaryMode: 'None'
    auxiliarySku: 'None'
  }
}
