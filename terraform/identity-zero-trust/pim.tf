# Privileged Identity Management: just-in-time, time-bound, approved elevation.
# https://learn.microsoft.com/entra/id-governance/privileged-identity-management/pim-configure

data "azurerm_subscription" "target" {
  subscription_id = var.pim_subscription_id
}

data "azurerm_role_definition" "contributor" {
  name  = "Contributor"
  scope = data.azurerm_subscription.target.id
}

data "azurerm_role_definition" "owner" {
  name  = "Owner"
  scope = data.azurerm_subscription.target.id
}

resource "time_static" "pim_start" {}

# Azure RBAC: the admin group is *eligible* for Contributor, never permanently assigned.
resource "azurerm_pim_eligible_role_assignment" "platform_admins_contributor" {
  scope              = data.azurerm_subscription.target.id
  role_definition_id = "${data.azurerm_subscription.target.id}${data.azurerm_role_definition.contributor.id}"
  principal_id       = azuread_group.pim_platform_admins.object_id
  justification      = "Platform team JIT access, managed in Terraform."

  schedule {
    start_date_time = time_static.pim_start.rfc3339
    expiration {
      duration_days = tonumber(trimsuffix(trimprefix(var.pim_eligibility_duration, "P"), "D"))
    }
  }

  ticket {
    system = "terraform"
    number = "identity-zero-trust"
  }
}

# Owner activation policy: MFA + justification + max duration, optional approval.
resource "azurerm_role_management_policy" "owner" {
  scope              = data.azurerm_subscription.target.id
  role_definition_id = data.azurerm_role_definition.owner.id

  activation_rules {
    maximum_duration                   = var.pim_activation_max_duration
    require_justification              = true
    require_multifactor_authentication = true
    require_approval                   = var.owner_activation_approver_group_object_id != null

    dynamic "approval_stage" {
      for_each = var.owner_activation_approver_group_object_id == null ? [] : [1]
      content {
        primary_approver {
          object_id = var.owner_activation_approver_group_object_id
          type      = "Group"
        }
      }
    }
  }

  active_assignment_rules {
    expire_after                       = "P15D"
    require_justification              = true
    require_multifactor_authentication = true
  }

  eligible_assignment_rules {
    expiration_required = true
    expire_after        = var.pim_eligibility_duration
  }

  notification_rules {
    eligible_activations {
      admin_notifications {
        notification_level    = "All"
        default_recipients    = true
        additional_recipients = []
      }
    }
  }
}

# Entra role: eligible (not active) Security Reader for the same group.
resource "azuread_directory_role_eligibility_schedule_request" "platform_admins_security_reader" {
  role_definition_id = "5d6b6bb7-de71-4623-b4af-96380a352509" # Security Reader
  principal_id       = azuread_group.pim_platform_admins.object_id
  directory_scope_id = "/"
  justification      = "Platform team read access to Defender / Entra security data, JIT via PIM."
}
