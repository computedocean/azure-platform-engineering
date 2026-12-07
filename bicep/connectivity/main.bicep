// Hub connectivity for an Azure Landing Zone, built from Azure Verified Modules (Bicep).
// Mirrors terraform/connectivity-hub so the two IaC languages can be compared side by side.
// AVM index: https://azure.github.io/Azure-Verified-Modules/indexes/bicep/bicep-resource-modules/
targetScope = 'subscription'

metadata name = 'ALZ hub connectivity'
metadata description = 'Hub VNet, NSG, central Private Link DNS and a private-endpoint-only Key Vault.'

@description('Hub region.')
param location string = deployment().location

@description('Short prefix used in resource names.')
@minLength(2)
@maxLength(8)
param resourcePrefix string = 'alz'

@description('Hub VNet CIDR (/22 or larger). Subnets are carved from it deterministically.')
param hubAddressSpace string = '10.0.0.0/22'

@description('Central Log Analytics workspace for diagnostics. Empty string disables diagnostics.')
param logAnalyticsWorkspaceResourceId string = ''

@description('Private Link DNS zones hosted centrally in the hub. Storage zones use environment() so the template works in sovereign clouds.')
param privateDnsZones string[] = [
  'privatelink.vaultcore.azure.net'
  'privatelink.blob.${environment().suffixes.storage}'
  'privatelink.file.${environment().suffixes.storage}'
  'privatelink.monitor.azure.com'
  // Microsoft Foundry + Agent Service dependencies
  'privatelink.services.ai.azure.com'
  'privatelink.openai.azure.com'
  'privatelink.cognitiveservices.azure.com'
  'privatelink.search.windows.net'
  'privatelink.documents.azure.com'
]

@description('Key Vault SKU. premium gives HSM-backed keys.')
@allowed([
  'standard'
  'premium'
])
param keyVaultSku string = 'premium'

@description('Tags applied to every resource.')
param tags object = {
  workload: 'connectivity'
  'managed-by': 'bicep'
}

var nameSuffix = '${resourcePrefix}-hub-${location}'
var diagnostics = empty(logAnalyticsWorkspaceResourceId)
  ? []
  : [
      {
        name: 'diag-to-central-law'
        workspaceResourceId: logAnalyticsWorkspaceResourceId
      }
    ]

resource hubRg 'Microsoft.Resources/resourceGroups@2025-04-01' = {
  name: 'rg-${nameSuffix}'
  location: location
  tags: tags
}

module nsg 'br/public:avm/res/network/network-security-group:0.5.4' = {
  scope: hubRg
  params: {
    name: 'nsg-${nameSuffix}'
    location: location
    tags: tags
    enableTelemetry: false
    securityRules: [
      {
        name: 'Allow-VNet-HTTPS-Inbound'
        properties: {
          priority: 100
          direction: 'Inbound'
          access: 'Allow'
          protocol: 'Tcp'
          sourceAddressPrefix: 'VirtualNetwork'
          sourcePortRange: '*'
          destinationAddressPrefix: 'VirtualNetwork'
          destinationPortRange: '443'
        }
      }
      {
        name: 'Deny-Internet-Inbound'
        properties: {
          priority: 4000
          direction: 'Inbound'
          access: 'Deny'
          protocol: '*'
          sourceAddressPrefix: 'Internet'
          sourcePortRange: '*'
          destinationAddressPrefix: '*'
          destinationPortRange: '*'
        }
      }
    ]
  }
}

module hubVnet 'br/public:avm/res/network/virtual-network:0.10.2' = {
  scope: hubRg
  params: {
    name: 'vnet-${nameSuffix}'
    location: location
    tags: tags
    enableTelemetry: false
    addressPrefixes: [
      hubAddressSpace
    ]
    diagnosticSettings: diagnostics
    subnets: [
      {
        name: 'GatewaySubnet'
        addressPrefix: cidrSubnet(hubAddressSpace, 27, 0)
      }
      {
        name: 'AzureFirewallSubnet'
        addressPrefix: cidrSubnet(hubAddressSpace, 26, 1)
      }
      {
        name: 'snet-private-endpoints'
        addressPrefix: cidrSubnet(hubAddressSpace, 26, 2)
        networkSecurityGroupResourceId: nsg.outputs.resourceId
        defaultOutboundAccess: false
      }
      {
        name: 'snet-shared-services'
        addressPrefix: cidrSubnet(hubAddressSpace, 26, 3)
        networkSecurityGroupResourceId: nsg.outputs.resourceId
        defaultOutboundAccess: false
      }
    ]
  }
}

module dnsZones 'br/public:avm/res/network/private-dns-zone:0.8.1' = [
  for zone in privateDnsZones: {
    scope: hubRg
    params: {
      name: zone
      tags: tags
      enableTelemetry: false
      virtualNetworkLinks: [
        {
          name: 'link-vnet-${nameSuffix}'
          virtualNetworkResourceId: hubVnet.outputs.resourceId
          registrationEnabled: false
        }
      ]
    }
  }
]

module keyVault 'br/public:avm/res/key-vault/vault:0.15.0' = {
  scope: hubRg
  params: {
    // Global name: 3-24 chars, stable per subscription.
    name: 'kv-${resourcePrefix}-hub-${take(uniqueString(subscription().id), 8)}'
    location: location
    tags: tags
    enableTelemetry: false
    sku: keyVaultSku
    enableRbacAuthorization: true
    enablePurgeProtection: true
    softDeleteRetentionInDays: 90
    publicNetworkAccess: 'Disabled'
    networkAcls: {
      bypass: 'None'
      defaultAction: 'Deny'
    }
    diagnosticSettings: diagnostics
    privateEndpoints: [
      {
        subnetResourceId: hubVnet.outputs.subnetResourceIds[2]
        privateDnsZoneGroup: {
          privateDnsZoneGroupConfigs: [
            {
              privateDnsZoneResourceId: dnsZones[indexOf(privateDnsZones, 'privatelink.vaultcore.azure.net')].outputs.resourceId
            }
          ]
        }
      }
    ]
    keys: [
      {
        name: 'cmk-platform'
        kty: keyVaultSku == 'premium' ? 'RSA-HSM' : 'RSA'
        keySize: 3072
        keyOps: [
          'wrapKey'
          'unwrapKey'
        ]
        rotationPolicy: {
          attributes: {
            expiryTime: 'P1Y'
          }
          lifetimeActions: [
            {
              action: {
                type: 'rotate'
              }
              trigger: {
                timeBeforeExpiry: 'P30D'
              }
            }
            {
              action: {
                type: 'notify'
              }
              trigger: {
                timeBeforeExpiry: 'P45D'
              }
            }
          ]
        }
      }
    ]
  }
}

output hubVnetResourceId string = hubVnet.outputs.resourceId
output keyVaultResourceId string = keyVault.outputs.resourceId
output privateDnsZoneResourceIds string[] = [for (zone, i) in privateDnsZones: dnsZones[i].outputs.resourceId]
