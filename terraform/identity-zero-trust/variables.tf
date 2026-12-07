variable "pim_subscription_id" {
  type        = string
  description = "Subscription where PIM-eligible Azure RBAC roles are granted (for example the landing zone subscription)."

  validation {
    condition     = can(regex("^[0-9a-fA-F]{8}-([0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12}$", var.pim_subscription_id))
    error_message = "pim_subscription_id must be a GUID."
  }
}

variable "ca_policy_state" {
  type        = string
  default     = "enabledForReportingButNotEnforced"
  description = "State for every Conditional Access policy. Ship in report-only, review sign-in logs / the CA insights workbook, then switch to enabled."

  validation {
    condition     = contains(["enabled", "disabled", "enabledForReportingButNotEnforced"], var.ca_policy_state)
    error_message = "ca_policy_state must be enabled, disabled or enabledForReportingButNotEnforced."
  }
}

variable "allowed_countries" {
  type        = list(string)
  default     = ["US"]
  description = "ISO 3166-1 alpha-2 codes. Sign-ins from anywhere else are blocked by CA006."
}

variable "risk_policies_enabled" {
  type        = bool
  default     = true
  description = "Create sign-in and user risk policies (CA004/CA005). These need Entra ID P2."
}

variable "pim_eligibility_duration" {
  type        = string
  default     = "P180D"
  description = "ISO 8601 duration an eligible assignment lasts before it must be renewed."
}

variable "pim_activation_max_duration" {
  type        = string
  default     = "PT4H"
  description = "Longest a user can hold an activated role."
}

variable "owner_activation_approver_group_object_id" {
  type        = string
  default     = null
  description = "Entra group whose members approve Owner activations. Null skips the approval stage."
}
