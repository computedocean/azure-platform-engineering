variable "management_subscription_id" {
  type        = string
  description = "Subscription that hosts the central Log Analytics workspace, automation account and data collection rules (the ALZ 'management' subscription)."

  validation {
    condition     = can(regex("^[0-9a-fA-F]{8}-([0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12}$", var.management_subscription_id))
    error_message = "management_subscription_id must be a GUID."
  }
}

variable "location" {
  type        = string
  default     = "southcentralus"
  description = "Default region for platform resources and policy-assigned managed identities."
}

variable "alz_library_ref" {
  type        = string
  default     = "2026.11.0"
  description = "Tag of the platform/alz library in Azure/Azure-Landing-Zones-Library."
}

variable "parent_management_group_id" {
  type        = string
  default     = null
  description = "Name of the management group to build the hierarchy under. Null means the tenant root group."
}

variable "resource_prefix" {
  type        = string
  default     = "alz"
  description = "Short prefix used in platform resource names."

  validation {
    condition     = can(regex("^[a-z0-9]{2,8}$", var.resource_prefix))
    error_message = "resource_prefix must be 2-8 lowercase letters or digits."
  }
}

variable "log_retention_days" {
  type        = number
  default     = 90
  description = "Log Analytics retention. 90 days keeps Microsoft Sentinel's included retention free."

  validation {
    condition     = var.log_retention_days >= 30 && var.log_retention_days <= 730
    error_message = "log_retention_days must be between 30 and 730."
  }
}

variable "sentinel_enabled" {
  type        = bool
  default     = true
  description = "Onboard the management workspace to Microsoft Sentinel."
}

variable "subscription_placement" {
  type = map(object({
    subscription_id       = string
    management_group_name = string
  }))
  default     = {}
  description = "Subscriptions to move into the ALZ hierarchy, for example { connectivity = { subscription_id = \"...\", management_group_name = \"connectivity\" } }."
}

variable "policy_enforcement_overrides" {
  type        = map(map(string))
  default     = {}
  description = "Per management group, per assignment enforcement mode overrides (Default or DoNotEnforce). Use DoNotEnforce to roll out a policy in audit-only mode first."
}

variable "enable_telemetry" {
  type        = bool
  default     = false
  description = "AVM module usage telemetry. Off by default for a lab."
}

variable "tags" {
  type = map(string)
  default = {
    workload   = "platform"
    managed-by = "terraform"
  }
  description = "Tags applied to platform resources."
}
