# The ALZ provider reads the Azure Landing Zones Library (archetypes, policy
# definitions, policy assignments) and computes the management group hierarchy.
# Pinning the library ref makes plans reproducible across runs.
# Library releases: https://github.com/Azure/Azure-Landing-Zones-Library/releases
provider "alz" {
  library_references = [
    {
      path = "platform/alz"
      ref  = var.alz_library_ref
    }
  ]
}

provider "azapi" {
  use_oidc = true
}

provider "azurerm" {
  features {}
  use_oidc        = true
  subscription_id = var.management_subscription_id
}
