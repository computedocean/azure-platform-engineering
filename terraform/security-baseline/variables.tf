variable "subscription_id" {
  type        = string
  description = "Subscription to baseline (Defender plans, security contact, policy)."

  validation {
    condition     = can(regex("^[0-9a-fA-F]{8}-([0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12}$", var.subscription_id))
    error_message = "subscription_id must be a GUID."
  }
}

variable "location" {
  type        = string
  default     = "southcentralus"
  description = "Region for the policy assignment managed identity."
}

variable "security_contact_email" {
  type        = string
  description = "Distribution list that receives Defender for Cloud alerts. Use a shared mailbox, not a person."
}

variable "security_contact_phone" {
  type        = string
  default     = null
  description = "Optional on-call number for Defender for Cloud high-severity alerts."
}

variable "guardrail_effect" {
  type        = string
  default     = "Audit"
  description = "Effect for the Zero Trust guardrail initiative. Start with Audit, move to Deny once compliance is clean."

  validation {
    condition     = contains(["Audit", "Deny", "Disabled"], var.guardrail_effect)
    error_message = "guardrail_effect must be Audit, Deny or Disabled."
  }
}
