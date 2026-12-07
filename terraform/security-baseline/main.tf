# Subscription security baseline:
#   1. Microsoft Defender for Cloud plans + security contact
#   2. Microsoft cloud security benchmark (MCSB) assignment
#   3. A custom "Zero Trust guardrails" initiative assembled from built-in policies
#
# In a full ALZ deployment the platform-landing-zone stack already assigns MCSB and
# Defender policies at management group scope; this stack is for standalone
# subscriptions or for tightening a single landing zone.

data "azurerm_subscription" "this" {
  subscription_id = var.subscription_id
}

# 1. Defender for Cloud ---------------------------------------------------------
# One resource per plan (not for_each) so reviewers and static scanners can read
# exactly what is on. https://learn.microsoft.com/azure/defender-for-cloud/defender-for-cloud-introduction
resource "azurerm_security_center_subscription_pricing" "cspm" {
  resource_type = "CloudPosture"
  tier          = "Standard"

  extension {
    name = "AgentlessVmScanning"
  }
  extension {
    name = "SensitiveDataDiscovery"
  }
}

resource "azurerm_security_center_subscription_pricing" "servers" {
  resource_type = "VirtualMachines"
  tier          = "Standard"
  subplan       = "P2"

  extension {
    name = "AgentlessVmScanning"
  }
  extension {
    name = "FileIntegrityMonitoring"
  }
}

resource "azurerm_security_center_subscription_pricing" "storage" {
  resource_type = "StorageAccounts"
  tier          = "Standard"
  subplan       = "DefenderForStorageV2"

  extension {
    name = "OnUploadMalwareScanning"
    additional_extension_properties = {
      CapGBPerMonthPerStorageAccount = "1000"
    }
  }
}

resource "azurerm_security_center_subscription_pricing" "key_vaults" {
  resource_type = "KeyVaults"
  tier          = "Standard"
  subplan       = "PerKeyVault"
}

resource "azurerm_security_center_subscription_pricing" "arm" {
  resource_type = "Arm"
  tier          = "Standard"
  subplan       = "PerSubscription"
}

resource "azurerm_security_center_subscription_pricing" "containers" {
  resource_type = "Containers"
  tier          = "Standard"

  extension {
    name = "ContainerRegistriesVulnerabilityAssessments"
  }
  extension {
    name = "AgentlessDiscoveryForKubernetes"
  }
}

resource "azurerm_security_center_contact" "soc" {
  name                = "default"
  email               = var.security_contact_email
  phone               = var.security_contact_phone
  alert_notifications = true
  alerts_to_admins    = true
}

# 2. Microsoft cloud security benchmark -----------------------------------------
# https://learn.microsoft.com/security/benchmark/azure/introduction
data "azurerm_policy_set_definition" "mcsb" {
  display_name = "Microsoft cloud security benchmark"
}

resource "azurerm_subscription_policy_assignment" "mcsb" {
  name                 = "mcsb"
  display_name         = "Microsoft cloud security benchmark"
  subscription_id      = data.azurerm_subscription.this.id
  policy_definition_id = data.azurerm_policy_set_definition.mcsb.id
  location             = var.location

  identity {
    type = "SystemAssigned"
  }
}

# 3. Zero Trust guardrails ------------------------------------------------------
# Built-ins are looked up by display name so no GUIDs are hard-coded.
locals {
  guardrail_policies = {
    kv_no_public_network = "Azure Key Vault should disable public network access"
    kv_keys_expire       = "Key Vault keys should have an expiration date"
    st_no_public_network = "Storage accounts should disable public network access"
    st_secure_transfer   = "Secure transfer to storage accounts should be enabled"
    nic_no_public_ip     = "Network interfaces should not have public IPs"
  }
}

data "azurerm_policy_definition" "guardrail" {
  for_each     = local.guardrail_policies
  display_name = each.value
}

resource "azurerm_policy_set_definition" "zero_trust_guardrails" {
  name         = "zero-trust-guardrails"
  display_name = "Zero Trust guardrails (private endpoints, no public IPs, key hygiene)"
  policy_type  = "Custom"
  description  = "Assume breach: deny public data-plane exposure and require key expiry. Managed in Terraform."

  metadata = jsonencode({
    category = "Security Center"
    version  = "1.0.0"
  })

  parameters = jsonencode({
    effect = {
      type          = "String"
      allowedValues = ["Audit", "Deny", "Disabled"]
      defaultValue  = "Audit"
      metadata      = { displayName = "Effect" }
    }
  })

  dynamic "policy_definition_reference" {
    for_each = data.azurerm_policy_definition.guardrail
    content {
      reference_id         = policy_definition_reference.key
      policy_definition_id = policy_definition_reference.value.id
      parameter_values     = jsonencode({ effect = { value = "[parameters('effect')]" } })
    }
  }
}

resource "azurerm_subscription_policy_assignment" "zero_trust_guardrails" {
  name                 = "zt-guardrails"
  display_name         = azurerm_policy_set_definition.zero_trust_guardrails.display_name
  subscription_id      = data.azurerm_subscription.this.id
  policy_definition_id = azurerm_policy_set_definition.zero_trust_guardrails.id

  parameters = jsonencode({
    effect = { value = var.guardrail_effect }
  })

  non_compliance_message {
    content = "Blocked by Zero Trust guardrails: use a private endpoint and do not expose public IPs. See docs/zero-trust.md."
  }
}
