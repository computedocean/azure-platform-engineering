# Microsoft Foundry in an application landing zone, following Microsoft's
# "Baseline Microsoft Foundry chat reference architecture in an Azure landing zone":
# https://learn.microsoft.com/azure/architecture/ai-ml/architecture/baseline-microsoft-foundry-landing-zone
#
#   - Spoke VNet peered to the platform hub; DNS zones are platform-owned (hub) and passed in.
#   - Foundry account with local (key) auth disabled, public network access off, private endpoints.
#   - Foundry Agent Service with VNet injection into a delegated subnet (scenario = "agent"),
#     and bring-your-own (BYOR) Cosmos DB, AI Search and Storage for agent state, all private.
#
# Built on the AVM pattern module:
# https://registry.terraform.io/modules/Azure/avm-ptn-aiml-ai-foundry/azurerm/latest

locals {
  base_name = "${var.workload_name}-${var.location}"
}

resource "azurerm_resource_group" "workload" {
  name     = "rg-${local.base_name}"
  location = var.location
  tags     = var.tags
}

module "spoke_vnet" {
  source  = "Azure/avm-res-network-virtualnetwork/azurerm"
  version = "0.23.0"

  name             = "vnet-${local.base_name}"
  location         = azurerm_resource_group.workload.location
  parent_id        = azurerm_resource_group.workload.id
  address_space    = [var.spoke_address_space]
  enable_telemetry = var.enable_telemetry
  tags             = var.tags

  subnets = {
    private_endpoints = {
      name                            = "snet-private-endpoints"
      address_prefix                  = cidrsubnet(var.spoke_address_space, 2, 0) # /24
      default_outbound_access_enabled = false
    }
    agents = {
      # Agent Service runs on a Container Apps environment injected into this subnet.
      name                            = "snet-agents-egress"
      address_prefix                  = cidrsubnet(var.spoke_address_space, 2, 1) # /24
      default_outbound_access_enabled = false
      delegations = [{
        name = "Microsoft.App.environments"
        service_delegation = {
          name = "Microsoft.App/environments"
        }
      }]
    }
  }

  peerings = var.hub_vnet_id == null ? {} : {
    to_hub = {
      name                               = "peer-${local.base_name}-to-hub"
      remote_virtual_network_resource_id = var.hub_vnet_id
      allow_forwarded_traffic            = true
      create_reverse_peering             = true
      reverse_name                       = "peer-hub-to-${local.base_name}"
      reverse_allow_forwarded_traffic    = true
    }
  }
}

module "foundry" {
  source  = "Azure/avm-ptn-aiml-ai-foundry/azurerm"
  version = "0.14.0"

  base_name                  = var.workload_name
  location                   = azurerm_resource_group.workload.location
  resource_group_resource_id = azurerm_resource_group.workload.id
  enable_telemetry           = var.enable_telemetry
  tags                       = var.tags

  ai_foundry = {
    create_ai_agent_service       = true
    disable_local_auth            = true
    private_dns_zone_resource_ids = [var.private_dns_zone_ids.openai, var.private_dns_zone_ids.cognitiveservices, var.private_dns_zone_ids.ai_services]
    network_injections = [{
      scenario                   = "agent"
      subnetArmId                = module.spoke_vnet.subnets["agents"].resource_id
      useMicrosoftManagedNetwork = false
    }]
    role_assignments = {
      for label, principal_id in var.foundry_admin_principal_ids : label => {
        role_definition_id_or_name = "Azure AI User"
        principal_id               = principal_id
      }
    }
  }

  ai_model_deployments = {
    for key, d in var.model_deployments : key => {
      name = d.name
      model = {
        format  = d.model_format
        name    = d.model_name
        version = d.model_version
      }
      scale = {
        type     = d.sku
        capacity = d.capacity
      }
    }
  }

  ai_projects = {
    chat = {
      name                       = "proj-${var.workload_name}-chat"
      display_name               = "${var.workload_name} chat"
      description                = "Baseline chat workload with Agent Service."
      create_project_connections = true
      cosmos_db_connection       = { new_resource_map_key = "this" }
      ai_search_connection       = { new_resource_map_key = "this" }
      storage_account_connection = { new_resource_map_key = "this" }
    }
  }

  # Bring-your-own agent dependencies, private only.
  create_byor                         = true
  create_private_endpoints            = true
  private_endpoint_subnet_resource_id = module.spoke_vnet.subnets["private_endpoints"].resource_id

  ai_search_definition = {
    this = { private_dns_zone_resource_id = var.private_dns_zone_ids.search }
  }
  cosmosdb_definition = {
    this = {
      private_dns_zone_resource_id = var.private_dns_zone_ids.cosmosdb
      consistency_level            = "Session"
    }
  }
  key_vault_definition = {
    this = { private_dns_zone_resource_id = var.private_dns_zone_ids.keyvault }
  }
  storage_account_definition = {
    this = {
      endpoints = {
        blob = {
          type                         = "blob"
          private_dns_zone_resource_id = var.private_dns_zone_ids.blob
        }
      }
    }
  }

  diagnostic_settings = var.log_analytics_workspace_id == null ? {} : {
    to_law = {
      name                  = "diag-to-central-law"
      workspace_resource_id = var.log_analytics_workspace_id
    }
  }
}
