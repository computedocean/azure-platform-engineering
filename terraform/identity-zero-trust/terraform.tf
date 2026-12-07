terraform {
  required_version = ">= 1.12, < 2.0"

  required_providers {
    azuread = {
      source  = "hashicorp/azuread"
      version = "~> 3.10"
    }
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.81"
    }
    time = {
      source  = "hashicorp/time"
      version = "~> 0.14"
    }
  }

  backend "azurerm" {
    use_oidc         = true
    use_azuread_auth = true
  }
}

provider "azuread" {
  use_oidc = true
}

provider "azurerm" {
  features {}
  use_oidc        = true
  subscription_id = var.pim_subscription_id
}
