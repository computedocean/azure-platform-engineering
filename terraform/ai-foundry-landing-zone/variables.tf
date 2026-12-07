variable "workload_subscription_id" {
  type        = string
  description = "Application landing zone subscription (under the Corp management group) that owns the Foundry workload."

  validation {
    condition     = can(regex("^[0-9a-fA-F]{8}-([0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12}$", var.workload_subscription_id))
    error_message = "workload_subscription_id must be a GUID."
  }
}

variable "location" {
  type        = string
  default     = "eastus2"
  description = "Region. Pick one where the models and Agent Service features you need are available."
}

variable "workload_name" {
  type        = string
  default     = "aichat"
  description = "Short workload name used in resource names (3-10 lowercase letters/digits)."

  validation {
    condition     = can(regex("^[a-z0-9]{3,10}$", var.workload_name))
    error_message = "workload_name must be 3-10 lowercase letters or digits."
  }
}

variable "spoke_address_space" {
  type        = string
  default     = "10.10.0.0/22"
  description = "Spoke VNet CIDR. Must not overlap the hub."
}

variable "hub_vnet_id" {
  type        = string
  default     = null
  description = "Hub VNet resource ID from the connectivity-hub stack. When set, the spoke peers to it (hub-side peering is created too)."
}

variable "private_dns_zone_ids" {
  type = object({
    ai_services       = string # privatelink.services.ai.azure.com
    openai            = string # privatelink.openai.azure.com
    cognitiveservices = string # privatelink.cognitiveservices.azure.com
    search            = string # privatelink.search.windows.net
    cosmosdb          = string # privatelink.documents.azure.com
    blob              = string # privatelink.blob.core.windows.net
    keyvault          = string # privatelink.vaultcore.azure.net
  })
  description = "Platform-owned Private Link DNS zones in the hub (outputs of connectivity-hub). In a landing zone the platform team, not the workload, owns DNS."
}

variable "model_deployments" {
  type = map(object({
    name          = string
    model_format  = optional(string, "OpenAI")
    model_name    = string
    model_version = string
    sku           = optional(string, "GlobalStandard")
    capacity      = optional(number, 1)
  }))
  default     = {}
  description = "Model deployments. Empty by default because model names/versions and regional availability change often; see terraform.tfvars.example."
}

variable "foundry_admin_principal_ids" {
  type        = map(string)
  default     = {}
  description = "label => Entra object ID granted the Azure AI User role on the Foundry resource. Use groups."
}

variable "log_analytics_workspace_id" {
  type        = string
  default     = null
  description = "Central workspace for Foundry diagnostics."
}

variable "enable_telemetry" {
  type        = bool
  default     = false
  description = "AVM module usage telemetry."
}

variable "tags" {
  type = map(string)
  default = {
    workload   = "ai-foundry"
    managed-by = "terraform"
  }
  description = "Tags applied to every resource."
}
