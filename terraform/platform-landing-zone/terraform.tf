terraform {
  required_version = ">= 1.12, < 2.0"

  required_providers {
    alz = {
      source  = "Azure/alz"
      version = "~> 0.22"
    }
    azapi = {
      source  = "Azure/azapi"
      version = "~> 2.14"
    }
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 5.16"
    }
  }

  # Remote state in an Azure Storage account, authenticated with OIDC (no access keys).
  # Supply the rest at init time:
  #   terraform init -backend-config=../backend.hcl -backend-config="key=platform-landing-zone.tfstate"
  # CI runs `terraform init -backend=false` for validation, so no subscription is needed there.
  backend "azurerm" {
    use_oidc         = true
    use_azuread_auth = true
  }
}
