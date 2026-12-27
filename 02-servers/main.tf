# ==============================================================================
# FILE: main.tf
# ------------------------------------------------------------------------------
# Provider, and what this layer reads from 01-directory's state.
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
  features {}
}

data "terraform_remote_state" "directory" {
  backend = "local"
  config  = { path = "${path.module}/../01-directory/terraform.tfstate" }
}

locals {
  dir      = data.terraform_remote_state.directory.outputs
  rg       = local.dir.resource_group
  location = local.dir.location
  tags     = { lab = "azure-files-ad-smb" }
}

resource "random_string" "suffix" {
  length  = 8
  special = false
  upper   = false
}
