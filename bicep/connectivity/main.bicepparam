using 'main.bicep'

param location = 'southcentralus'
param resourcePrefix = 'alz'
param hubAddressSpace = '10.0.0.0/22'
param keyVaultSku = 'premium'
// Set to the workspace created by the platform deployment, or leave empty.
param logAnalyticsWorkspaceResourceId = ''
