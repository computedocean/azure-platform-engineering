# Conditional Access as code, modeled on Microsoft's CA templates.
# https://learn.microsoft.com/entra/identity/conditional-access/concept-conditional-access-policy-common
# Every policy:
#   - excludes the break-glass group
#   - deploys in report-only mode by default (var.ca_policy_state)

locals {
  # Built-in Entra role template IDs (same in every tenant).
  # https://learn.microsoft.com/entra/identity/role-based-access-control/permissions-reference
  privileged_role_template_ids = [
    "62e90394-69f5-4237-9190-012177145e10", # Global Administrator
    "e8611ab8-c189-46e8-94e1-60213ab1f814", # Privileged Role Administrator
    "194ae4cb-b126-40b2-bd5b-6091b380977d", # Security Administrator
    "b1be1c3e-b65d-4f19-8427-f6fa0d97feb9", # Conditional Access Administrator
    "9b895d92-2cd3-44c7-9d02-a6ac2d5ea5c3", # Application Administrator
    "158c047a-c907-4556-b7ef-446551a6b5f7", # Cloud Application Administrator
    "fe930be7-5e62-47db-91af-98c3a49a38b1", # User Administrator
    "c4e39bd9-1100-46d3-8c65-fb160da0071f", # Authentication Administrator
    "729827e3-9c14-49f7-bb1b-9608f156bbb8", # Helpdesk Administrator
    "29232cdf-9323-42fd-ade2-1d097af3e4de", # Exchange Administrator
    "f28a1f50-f6e7-4571-818b-6a12f2af6b6c", # SharePoint Administrator
  ]

  # Built-in authentication strength: phishing-resistant MFA (FIDO2, Windows Hello for Business, certificate-based).
  # https://learn.microsoft.com/entra/identity/authentication/concept-authentication-strengths
  phishing_resistant_strength_id = "/policies/authenticationStrengthPolicies/00000000-0000-0000-0000-000000000004"

  # "Windows Azure Service Management API": portal, CLI, PowerShell, ARM.
  azure_management_app_id = "797f4846-ba00-4fd7-ba43-dac1f8f63013"

  break_glass = [azuread_group.ca_exclude_break_glass.object_id]
}

resource "azuread_named_location" "allowed_countries" {
  display_name = "Allowed countries"
  country {
    countries_and_regions                 = var.allowed_countries
    include_unknown_countries_and_regions = false
  }
}

resource "azuread_conditional_access_policy" "ca001_mfa_all_users" {
  display_name = "CA001-Global-AllApps-AnyPlatform-RequireMFA"
  state        = var.ca_policy_state

  conditions {
    client_app_types = ["all"]
    applications {
      included_applications = ["All"]
    }
    users {
      included_users  = ["All"]
      excluded_groups = local.break_glass
    }
  }

  grant_controls {
    operator          = "OR"
    built_in_controls = ["mfa"]
  }
}

resource "azuread_conditional_access_policy" "ca002_block_legacy_auth" {
  display_name = "CA002-Global-AllApps-LegacyAuth-Block"
  state        = var.ca_policy_state

  conditions {
    client_app_types = ["exchangeActiveSync", "other"]
    applications {
      included_applications = ["All"]
    }
    users {
      included_users  = ["All"]
      excluded_groups = local.break_glass
    }
  }

  grant_controls {
    operator          = "OR"
    built_in_controls = ["block"]
  }
}

resource "azuread_conditional_access_policy" "ca003_admins_phishing_resistant" {
  display_name = "CA003-Admins-AllApps-AnyPlatform-RequirePhishingResistantMFA"
  state        = var.ca_policy_state

  conditions {
    client_app_types = ["all"]
    applications {
      included_applications = ["All"]
    }
    users {
      included_roles  = local.privileged_role_template_ids
      excluded_groups = local.break_glass
    }
  }

  grant_controls {
    operator                          = "OR"
    authentication_strength_policy_id = local.phishing_resistant_strength_id
  }

  session_controls {
    sign_in_frequency        = 4
    sign_in_frequency_period = "hours"
    persistent_browser_mode  = "never"
  }
}

resource "azuread_conditional_access_policy" "ca004_block_high_signin_risk" {
  count        = var.risk_policies_enabled ? 1 : 0
  display_name = "CA004-Global-AllApps-HighSignInRisk-Block"
  state        = var.ca_policy_state

  conditions {
    client_app_types    = ["all"]
    sign_in_risk_levels = ["high"]
    applications {
      included_applications = ["All"]
    }
    users {
      included_users  = ["All"]
      excluded_groups = local.break_glass
    }
  }

  grant_controls {
    operator          = "OR"
    built_in_controls = ["block"]
  }
}

resource "azuread_conditional_access_policy" "ca005_high_user_risk_password_change" {
  count        = var.risk_policies_enabled ? 1 : 0
  display_name = "CA005-Global-AllApps-HighUserRisk-RequireMFAAndPasswordChange"
  state        = var.ca_policy_state

  conditions {
    client_app_types = ["all"]
    user_risk_levels = ["high"]
    applications {
      included_applications = ["All"]
    }
    users {
      included_users  = ["All"]
      excluded_groups = local.break_glass
    }
  }

  grant_controls {
    operator          = "AND"
    built_in_controls = ["mfa", "passwordChange"]
  }

  session_controls {
    sign_in_frequency_interval = "everyTime"
  }
}

resource "azuread_conditional_access_policy" "ca006_block_outside_allowed_countries" {
  display_name = "CA006-Global-AllApps-OutsideAllowedCountries-Block"
  state        = var.ca_policy_state

  conditions {
    client_app_types = ["all"]
    applications {
      included_applications = ["All"]
    }
    users {
      included_users  = ["All"]
      excluded_groups = local.break_glass
    }
    locations {
      included_locations = ["All"]
      excluded_locations = [azuread_named_location.allowed_countries.id]
    }
  }

  grant_controls {
    operator          = "OR"
    built_in_controls = ["block"]
  }
}

resource "azuread_conditional_access_policy" "ca007_azure_management_mfa" {
  display_name = "CA007-Global-AzureManagement-RequireMFA"
  state        = var.ca_policy_state

  conditions {
    client_app_types = ["all"]
    applications {
      included_applications = [local.azure_management_app_id]
    }
    users {
      included_users  = ["All"]
      excluded_groups = local.break_glass
    }
  }

  grant_controls {
    operator          = "OR"
    built_in_controls = ["mfa"]
  }
}
