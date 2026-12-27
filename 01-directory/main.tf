# ==============================================================================
# FILE: main.tf
# ------------------------------------------------------------------------------
# Provider, resource group and tags for the directory layer.
# ==============================================================================

terraform {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 5.13"
    }
  }
}

provider "azurerm" {
  features {
    # Vault names stay reserved after a delete unless the vault is purged.
    key_vault {
      purge_soft_delete_on_destroy    = true
      recover_soft_deleted_key_vaults = false
    }
    resource_group {
      prevent_deletion_if_contains_resources = false
    }
  }
}

data "azurerm_client_config" "current" {}

locals {
  tags = { lab = "azure-files-ad-smb" }
}

resource "azurerm_resource_group" "lab" {
  name     = "azure-files-ad-smb-rg"
  location = var.location
  tags     = local.tags
}
