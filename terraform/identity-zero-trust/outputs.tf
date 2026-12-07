output "break_glass_group_object_id" {
  description = "Object ID of the CA exclusion group. Maester tests check every policy excludes it."
  value       = azuread_group.ca_exclude_break_glass.object_id
}

output "conditional_access_policy_ids" {
  description = "IDs of the CA policies managed here."
  value = concat(
    [
      azuread_conditional_access_policy.ca001_mfa_all_users.id,
      azuread_conditional_access_policy.ca002_block_legacy_auth.id,
      azuread_conditional_access_policy.ca003_admins_phishing_resistant.id,
      azuread_conditional_access_policy.ca006_block_outside_allowed_countries.id,
      azuread_conditional_access_policy.ca007_azure_management_mfa.id,
    ],
    azuread_conditional_access_policy.ca004_block_high_signin_risk[*].id,
    azuread_conditional_access_policy.ca005_high_user_risk_password_change[*].id,
  )
}
