// CAF / ALZ management group hierarchy plus baseline guardrail policy, in Bicep with AVM.
// Deploy at the tenant root group (or any parent management group):
//   az deployment mg create --management-group-id <parent> --location southcentralus \
//     --template-file main.bicep --parameters main.bicepparam
// Hierarchy reference: https://learn.microsoft.com/azure/cloud-adoption-framework/ready/landing-zone/design-area/resource-org-management-groups
//
// The Terraform stack (terraform/platform-landing-zone) deploys the *full* ALZ policy
// library through avm-ptn-alz. This Bicep version is intentionally smaller: it shows
// the hierarchy and two foundational assignments so the pattern is easy to read.
targetScope = 'managementGroup'

metadata name = 'ALZ management group hierarchy'
metadata description = 'Intermediate root, platform, landing zones, sandbox and decommissioned management groups with baseline policy.'

@description('Prefix for management group names, e.g. alz -> alz-platform, alz-landingzones-corp.')
@minLength(2)
@maxLength(10)
param prefix string = 'alz'

@description('Display name of the intermediate root management group.')
param intermediateRootDisplayName string = 'Azure Landing Zones'

@description('Regions where resources may be created.')
param allowedLocations string[] = [
  'southcentralus'
  'centralus'
]

@description('Region recorded on the deployment and on policy assignment identities.')
param location string = deployment().location

@description('Default (enforce) or DoNotEnforce (audit-style rollout) for the guardrail assignments.')
@allowed([
  'Default'
  'DoNotEnforce'
])
param enforcementMode string = 'DoNotEnforce'

var parentId = managementGroup().name

// Child management groups, ordered parent-before-child so batchSize(1) can create them safely.
var childGroups = [
  { name: '${prefix}-platform', displayName: 'Platform', parent: prefix }
  { name: '${prefix}-landingzones', displayName: 'Landing Zones', parent: prefix }
  { name: '${prefix}-sandbox', displayName: 'Sandbox', parent: prefix }
  { name: '${prefix}-decommissioned', displayName: 'Decommissioned', parent: prefix }
  { name: '${prefix}-platform-management', displayName: 'Management', parent: '${prefix}-platform' }
  { name: '${prefix}-platform-connectivity', displayName: 'Connectivity', parent: '${prefix}-platform' }
  { name: '${prefix}-platform-identity', displayName: 'Identity', parent: '${prefix}-platform' }
  { name: '${prefix}-platform-security', displayName: 'Security', parent: '${prefix}-platform' }
  { name: '${prefix}-landingzones-corp', displayName: 'Corp', parent: '${prefix}-landingzones' }
  { name: '${prefix}-landingzones-online', displayName: 'Online', parent: '${prefix}-landingzones' }
]

module intermediateRoot 'br/public:avm/res/management/management-group:0.2.0' = {
  scope: managementGroup()
  params: {
    name: prefix
    displayName: intermediateRootDisplayName
    parentId: parentId
    location: location
    enableTelemetry: false
  }
}

@batchSize(1)
module children 'br/public:avm/res/management/management-group:0.2.0' = [
  for mg in childGroups: {
    scope: managementGroup()
    name: 'mg-${mg.name}'
    params: {
      name: mg.name
      displayName: mg.displayName
      parentId: mg.parent
      location: location
      enableTelemetry: false
    }
    dependsOn: [
      intermediateRoot
    ]
  }
]

// Built-in policy: Allowed locations
// https://learn.microsoft.com/azure/governance/policy/samples/built-in-policies#general
module allowedLocationsAssignment 'br/public:avm/ptn/authorization/policy-assignment:0.5.4' = {
  scope: managementGroup(prefix)
  params: {
    name: 'allowed-locations'
    displayName: 'Allowed locations'
    policyDefinitionId: '/providers/Microsoft.Authorization/policyDefinitions/e56962a6-4747-49cd-b67b-bf8b01975c4c'
    definitionVersion: '1.*.*'
    parameters: {
      listOfAllowedLocations: {
        value: allowedLocations
      }
    }
    identity: 'None'
    enforcementMode: enforcementMode
    managementGroupId: prefix
    location: location
    enableTelemetry: false
    nonComplianceMessages: [
      {
        message: 'Resources must be deployed to an approved region.'
      }
    ]
  }
  dependsOn: [
    intermediateRoot
  ]
}

// Built-in initiative: Microsoft cloud security benchmark (audit)
// https://learn.microsoft.com/security/benchmark/azure/introduction
module mcsbAssignment 'br/public:avm/ptn/authorization/policy-assignment:0.5.4' = {
  scope: managementGroup(prefix)
  params: {
    name: 'mcsb'
    displayName: 'Microsoft cloud security benchmark'
    policyDefinitionId: '/providers/Microsoft.Authorization/policySetDefinitions/1f3afdf9-d0c9-4c3d-847f-89da613e70a8'
    definitionVersion: '*.*.*'
    identity: 'None'
    enforcementMode: 'Default'
    managementGroupId: prefix
    location: location
    enableTelemetry: false
  }
  dependsOn: [
    intermediateRoot
  ]
}

output intermediateRootResourceId string = intermediateRoot.outputs.resourceId
output childManagementGroupNames string[] = [for (mg, i) in childGroups: children[i].outputs.name]
