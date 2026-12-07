variable "connectivity_subscription_id" {
  type        = string
  description = "Subscription for the hub network (the ALZ 'connectivity' subscription)."

  validation {
    condition     = can(regex("^[0-9a-fA-F]{8}-([0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12}$", var.connectivity_subscription_id))
    error_message = "connectivity_subscription_id must be a GUID."
  }
}

variable "location" {
  type        = string
  default     = "southcentralus"
  description = "Hub region."
}

variable "resource_prefix" {
  type        = string
  default     = "alz"
  description = "Short prefix used in resource names."
}

variable "hub_address_space" {
  type        = string
  default     = "10.0.0.0/22"
  description = "Hub VNet CIDR. Subnets are carved from it with cidrsubnet() so the layout stays deterministic."

  validation {
    condition     = can(cidrhost(var.hub_address_space, 0)) && tonumber(split("/", var.hub_address_space)[1]) <= 22
    error_message = "hub_address_space must be a valid CIDR of /22 or larger."
  }
}

variable "log_analytics_workspace_id" {
  type        = string
  default     = null
  description = "Central workspace from the platform-landing-zone stack. When set, Key Vault diagnostics are sent there."
}

variable "private_dns_zones" {
  type = set(string)
  default = [
    "privatelink.vaultcore.azure.net",
    "privatelink.blob.core.windows.net",
    "privatelink.file.core.windows.net",
    "privatelink.monitor.azure.com",
    # Microsoft Foundry + Agent Service dependencies (see terraform/ai-foundry-landing-zone)
    "privatelink.services.ai.azure.com",
    "privatelink.openai.azure.com",
    "privatelink.cognitiveservices.azure.com",
    "privatelink.search.windows.net",
    "privatelink.documents.azure.com",
  ]
  description = "Private Link DNS zones hosted centrally in the hub and linked to it. Names follow https://learn.microsoft.com/azure/private-link/private-endpoint-dns."
}

variable "key_vault_sku" {
  type        = string
  default     = "premium"
  description = "premium gives HSM-backed keys (FIPS 140-3 Level 3 on HSM Platform 2)."

  validation {
    condition     = contains(["standard", "premium"], var.key_vault_sku)
    error_message = "key_vault_sku must be standard or premium."
  }
}

variable "key_vault_admin_principal_ids" {
  type        = map(string)
  default     = {}
  description = "Map of label => Entra object ID granted Key Vault Administrator. Prefer a PIM-eligible group over named users."
}

variable "enable_telemetry" {
  type        = bool
  default     = false
  description = "AVM module usage telemetry."
}

variable "tags" {
  type = map(string)
  default = {
    workload   = "connectivity"
    managed-by = "terraform"
  }
  description = "Tags applied to every resource."
}
