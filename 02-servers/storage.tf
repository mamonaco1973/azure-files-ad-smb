# ==============================================================================
# FILE: storage.tf
# ------------------------------------------------------------------------------
# A Standard storage account with one SMB share, reachable only through a
# private endpoint. join-storage.sh gives the account its identity in the
# Samba domain afterwards: that takes a Kerberos key only Azure can generate
# and a computer account only the DC can create.
# ==============================================================================

resource "azurerm_storage_account" "files" {
  # 13 characters: a computer account name can have at most 15.
  name                     = "smbad${random_string.suffix.result}"
  resource_group_name      = local.rg
  location                 = local.location
  account_kind             = "StorageV2"
  account_tier             = "Standard"
  account_replication_type = "LRS"
  public_network_access    = "Disabled"
  tags                     = local.tags

  # Set by join-storage.sh, which knows the domain's SIDs.
  lifecycle {
    ignore_changes = [azure_files_authentication]
  }
}

resource "azurerm_storage_share" "shared" {
  name               = "shared"
  storage_account_id = azurerm_storage_account.files.id
  quota              = 10
}

# ==============================================================================
# PRIVATE ENDPOINT AND DNS
# ------------------------------------------------------------------------------
# Clients keep using <account>.file.core.windows.net, the name in the
# Kerberos ticket. Azure DNS answers it with the endpoint's private IP.
# ==============================================================================

resource "azurerm_private_dns_zone" "file" {
  name                = "privatelink.file.core.windows.net"
  resource_group_name = local.rg
  tags                = local.tags
}

resource "azurerm_private_dns_zone_virtual_network_link" "file" {
  name                = "files-vnet-link"
  private_dns_zone_id = azurerm_private_dns_zone.file.id
  virtual_network_id  = local.dir.vnet_id
  tags                = local.tags
}

resource "azurerm_private_endpoint" "file" {
  name                = "files-pe"
  location            = local.location
  resource_group_name = local.rg
  subnet_id           = local.dir.vm_subnet_id
  tags                = local.tags

  private_service_connection {
    name                           = "files-psc"
    private_connection_resource_id = azurerm_storage_account.files.id
    subresource_names              = ["file"]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "file"
    private_dns_zone_ids = [azurerm_private_dns_zone.file.id]
  }
}
