# Break-glass exclusion group: every CA policy excludes it so a misconfigured
# policy can never lock out the tenant. Membership (two cloud-only emergency
# accounts with FIDO2 keys) is managed out of band and alerted on in Sentinel.
# https://learn.microsoft.com/entra/identity/role-based-access-control/security-emergency-access
resource "azuread_group" "ca_exclude_break_glass" {
  display_name            = "CA-Exclude-BreakGlass"
  description             = "Emergency access accounts excluded from all Conditional Access policies. Changes are alerted."
  security_enabled        = true
  mail_enabled            = false
  prevent_duplicate_names = true
}

# Role-assignable group used as the PIM principal. Granting roles to groups
# (not people) keeps access reviews and joiner/mover/leaver simple.
resource "azuread_group" "pim_platform_admins" {
  display_name            = "PIM-Platform-Admins"
  description             = "Eligible (not active) for platform admin roles through PIM."
  security_enabled        = true
  mail_enabled            = false
  assignable_to_role      = true
  prevent_duplicate_names = true
}
