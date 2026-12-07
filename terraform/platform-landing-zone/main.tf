# Azure Landing Zone (CAF / ALZ) platform layer built from Azure Verified Modules.
#
#   module.management  -> avm-ptn-alz-management: Log Analytics, Automation, AMA data collection rules, Sentinel
#   module.alz         -> avm-ptn-alz: management group hierarchy + the ALZ policy and role baseline
#
# Docs:
#   https://azure.github.io/Azure-Landing-Zones/terraform/
#   https://registry.terraform.io/modules/Azure/avm-ptn-alz/azurerm/latest
#   https://registry.terraform.io/modules/Azure/avm-ptn-alz-management/azurerm/latest

data "azapi_client_config" "current" {}

locals {
  parent_management_group_id   = coalesce(var.parent_management_group_id, data.azapi_client_config.current.tenant_id)
  resource_group_name          = "rg-${var.resource_prefix}-management-${var.location}"
  log_analytics_workspace_name = "law-${var.resource_prefix}-management-${var.location}"
  automation_account_name      = "aa-${var.resource_prefix}-management-${var.location}"
  ama_identity_name            = "uami-${var.resource_prefix}-ama-${var.location}"

  # ALZ policies need resource IDs of the management resources before they exist.
  # Build them deterministically instead of waiting on apply-time outputs.
  rg_id_args = [var.management_subscription_id, local.resource_group_name]

  policy_assignments_to_modify = {
    for mg, assignments in var.policy_enforcement_overrides : mg => {
      policy_assignments = {
        for name, mode in assignments : name => { enforcement_mode = mode }
      }
    }
  }
}

module "management" {
  source  = "Azure/avm-ptn-alz-management/azurerm"
  version = "0.10.0"

  location                                  = var.location
  resource_group_name                       = local.resource_group_name
  log_analytics_workspace_name              = local.log_analytics_workspace_name
  log_analytics_workspace_retention_in_days = var.log_retention_days
  automation_account_name                   = local.automation_account_name
  sentinel_onboarding                       = var.sentinel_enabled ? {} : null
  user_assigned_managed_identities = {
    ama = { name = local.ama_identity_name }
  }
  enable_telemetry = var.enable_telemetry
  tags             = var.tags
}

module "alz" {
  source  = "Azure/avm-ptn-alz/azurerm"
  version = "0.24.0"

  architecture_name      = "alz"
  location               = var.location
  parent_resource_id     = local.parent_management_group_id
  subscription_placement = var.subscription_placement
  enable_telemetry       = var.enable_telemetry

  # Do not assign DeployIfNotExists policies until the resources they reference exist.
  policy_assignments_dependencies = [
    module.management.data_collection_rule_ids,
    module.management.resource_id,
    module.management.user_assigned_identity_ids,
  ]

  policy_assignments_to_modify = local.policy_assignments_to_modify

  policy_default_values = {
    log_analytics_workspace_id                  = jsonencode({ value = provider::azapi::resource_group_resource_id(local.rg_id_args[0], local.rg_id_args[1], "Microsoft.OperationalInsights/workspaces", [local.log_analytics_workspace_name]) })
    ama_change_tracking_data_collection_rule_id = jsonencode({ value = provider::azapi::resource_group_resource_id(local.rg_id_args[0], local.rg_id_args[1], "Microsoft.Insights/dataCollectionRules", ["dcr-change-tracking"]) })
    ama_mdfc_sql_data_collection_rule_id        = jsonencode({ value = provider::azapi::resource_group_resource_id(local.rg_id_args[0], local.rg_id_args[1], "Microsoft.Insights/dataCollectionRules", ["dcr-defender-sql"]) })
    ama_vm_insights_data_collection_rule_id     = jsonencode({ value = provider::azapi::resource_group_resource_id(local.rg_id_args[0], local.rg_id_args[1], "Microsoft.Insights/dataCollectionRules", ["dcr-vm-insights"]) })
    ama_user_assigned_managed_identity_id       = jsonencode({ value = provider::azapi::resource_group_resource_id(local.rg_id_args[0], local.rg_id_args[1], "Microsoft.ManagedIdentity/userAssignedIdentities", [local.ama_identity_name]) })
    ama_user_assigned_managed_identity_name     = jsonencode({ value = local.ama_identity_name })
  }
}
