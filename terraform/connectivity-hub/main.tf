# Hub network for a hub-and-spoke ALZ topology, built from Azure Verified Modules.
# Zero Trust network controls shown here:
#   - subnets have no default outbound internet access
#   - NSG denies inbound from Internet explicitly (with logging via diagnostics)
#   - Key Vault is private-endpoint only (public network access disabled, firewall default deny)
#   - Private DNS zones are hosted centrally so spokes resolve Private Link names through the hub
#
# GatewaySubnet and AzureFirewallSubnet are reserved but no gateway/firewall is deployed by default,
# because both bill hourly. See docs/architecture.md for the full topology.

data "azurerm_client_config" "current" {}

locals {
  name_suffix = "${var.resource_prefix}-hub-${var.location}"

  # /22 hub split into deterministic /26 and /27 slices.
  subnets = {
    gateway = {
      name           = "GatewaySubnet"
      address_prefix = cidrsubnet(var.hub_address_space, 5, 0) # /27
      nsg            = false
    }
    firewall = {
      name           = "AzureFirewallSubnet"
      address_prefix = cidrsubnet(var.hub_address_space, 4, 1) # /26
      nsg            = false
    }
    private_endpoints = {
      name           = "snet-private-endpoints"
      address_prefix = cidrsubnet(var.hub_address_space, 4, 2) # /26
      nsg            = true
    }
    shared_services = {
      name           = "snet-shared-services"
      address_prefix = cidrsubnet(var.hub_address_space, 4, 3) # /26
      nsg            = true
    }
  }
}

resource "azurerm_resource_group" "hub" {
  name     = "rg-${local.name_suffix}"
  location = var.location
  tags     = var.tags
}

module "nsg" {
  source  = "Azure/avm-res-network-networksecuritygroup/azurerm"
  version = "0.7.0"

  name             = "nsg-${local.name_suffix}"
  location         = azurerm_resource_group.hub.location
  parent_id        = azurerm_resource_group.hub.id
  enable_telemetry = var.enable_telemetry
  tags             = var.tags

  security_rules = {
    allow_vnet_inbound_https = {
      name                       = "Allow-VNet-HTTPS-Inbound"
      description                = "Private endpoint traffic from inside the hub/spokes only."
      priority                   = 100
      direction                  = "Inbound"
      access                     = "Allow"
      protocol                   = "Tcp"
      source_address_prefix      = "VirtualNetwork"
      source_port_range          = "*"
      destination_address_prefix = "VirtualNetwork"
      destination_port_range     = "443"
    }
    deny_internet_inbound = {
      name                       = "Deny-Internet-Inbound"
      description                = "Explicit deny so the intent is visible in flow logs and policy reviews."
      priority                   = 4000
      direction                  = "Inbound"
      access                     = "Deny"
      protocol                   = "*"
      source_address_prefix      = "Internet"
      source_port_range          = "*"
      destination_address_prefix = "*"
      destination_port_range     = "*"
    }
  }
}

module "hub_vnet" {
  source  = "Azure/avm-res-network-virtualnetwork/azurerm"
  version = "0.23.0"

  name             = "vnet-${local.name_suffix}"
  location         = azurerm_resource_group.hub.location
  parent_id        = azurerm_resource_group.hub.id
  address_space    = [var.hub_address_space]
  enable_telemetry = var.enable_telemetry
  tags             = var.tags

  subnets = {
    for key, s in local.subnets : key => {
      name                            = s.name
      address_prefix                  = s.address_prefix
      default_outbound_access_enabled = false
      network_security_group          = s.nsg ? { id = module.nsg.resource_id } : null
    }
  }
}

module "private_dns" {
  source   = "Azure/avm-res-network-privatednszone/azurerm"
  version  = "0.6.0"
  for_each = var.private_dns_zones

  domain_name      = each.value
  parent_id        = azurerm_resource_group.hub.id
  enable_telemetry = var.enable_telemetry
  tags             = var.tags

  virtual_network_links = {
    hub = {
      name               = "link-${module.hub_vnet.name}"
      virtual_network_id = module.hub_vnet.resource_id
    }
  }
}

module "key_vault" {
  source  = "Azure/avm-res-keyvault-vault/azurerm"
  version = "0.13.2"

  # Key Vault names are global and 3-24 chars; a hash of the subscription keeps it unique and stable.
  name             = "kv-${var.resource_prefix}-hub-${substr(sha1(var.connectivity_subscription_id), 0, 8)}"
  location         = azurerm_resource_group.hub.location
  parent_id        = azurerm_resource_group.hub.id
  tenant_id        = data.azurerm_client_config.current.tenant_id
  sku_name         = var.key_vault_sku
  enable_telemetry = var.enable_telemetry
  tags             = var.tags

  # RBAC data plane, no access policies, no public endpoint.
  legacy_access_policies_enabled = false
  public_network_access_enabled  = false
  purge_protection_enabled       = true
  soft_delete_retention_days     = 90
  network_acls = {
    bypass         = "None"
    default_action = "Deny"
  }

  private_endpoints = {
    hub = {
      subnet_resource_id            = module.hub_vnet.subnets["private_endpoints"].resource_id
      private_dns_zone_resource_ids = [module.private_dns["privatelink.vaultcore.azure.net"].resource_id]
    }
  }

  role_assignments = {
    for label, principal_id in var.key_vault_admin_principal_ids : label => {
      role_definition_id_or_name = "Key Vault Administrator"
      principal_id               = principal_id
    }
  }

  diagnostic_settings = var.log_analytics_workspace_id == null ? {} : {
    to_law = {
      name                  = "diag-to-central-law"
      workspace_resource_id = var.log_analytics_workspace_id
    }
  }

  # A customer-managed key with an automatic rotation policy. Rotation is the
  # crypto-agility habit that makes a later move to post-quantum key types an
  # operational change instead of a redesign (see docs/post-quantum/).
  keys = {
    cmk = {
      name     = "cmk-platform"
      key_type = var.key_vault_sku == "premium" ? "RSA-HSM" : "RSA"
      key_size = 3072
      key_opts = ["wrapKey", "unwrapKey"]
      rotation_policy = {
        automatic = {
          time_before_expiry = "P30D"
        }
        expire_after         = "P1Y"
        notify_before_expiry = "P45D"
      }
    }
  }
}
