output "enabled_defender_plans" {
  description = "Defender for Cloud plans that are on."
  value = sort([
    azurerm_security_center_subscription_pricing.cspm.resource_type,
    azurerm_security_center_subscription_pricing.servers.resource_type,
    azurerm_security_center_subscription_pricing.storage.resource_type,
    azurerm_security_center_subscription_pricing.key_vaults.resource_type,
    azurerm_security_center_subscription_pricing.arm.resource_type,
    azurerm_security_center_subscription_pricing.containers.resource_type,
  ])
}

output "guardrail_initiative_id" {
  description = "Resource ID of the custom Zero Trust initiative."
  value       = azurerm_policy_set_definition.zero_trust_guardrails.id
}
