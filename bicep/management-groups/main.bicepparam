using 'main.bicep'

param prefix = 'alz'
param intermediateRootDisplayName = 'Azure Landing Zones'
param allowedLocations = [
  'southcentralus'
  'centralus'
]
param location = 'southcentralus'
param enforcementMode = 'DoNotEnforce'
