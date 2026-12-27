# ==============================================================================
# FILE: linux.tf
# ------------------------------------------------------------------------------
# The Linux client: Ubuntu 26.04, joined to the domain with SSSD.
# ==============================================================================

resource "azurerm_public_ip" "linux" {
  name                = "linux-pip"
  location            = local.location
  resource_group_name = local.rg
  allocation_method   = "Static"
  sku                 = "Standard"
  domain_name_label   = "files-linux-${random_string.suffix.result}"
  tags                = local.tags
}

resource "azurerm_network_interface" "linux" {
  name                = "linux-nic"
  location            = local.location
  resource_group_name = local.rg
  tags                = local.tags

  ip_configuration {
    name                          = "internal"
    subnet_id                     = local.dir.vm_subnet_id
    private_ip_address_allocation = "Dynamic"
    public_ip_address_id          = azurerm_public_ip.linux.id
  }
}

resource "azurerm_linux_virtual_machine" "client" {
  name                            = "files-linux"
  location                        = local.location
  resource_group_name             = local.rg
  size                            = "Standard_B1s"
  admin_username                  = "sysadmin"
  admin_password                  = local.dir.logins["sysadmin"].password
  disable_password_authentication = false
  network_interface_ids           = [azurerm_network_interface.linux.id]
  tags                            = local.tags

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "StandardSSD_LRS"
  }

  source_image_reference {
    publisher = "canonical"
    offer     = "ubuntu-26_04-lts"
    sku       = "server"
    version   = "latest"
  }

  custom_data = base64encode(templatefile("${path.module}/scripts/linux.sh", {
    dns_zone       = local.dir.dns_zone
    realm          = local.dir.realm
    admin_password = local.dir.logins["admin"].password
    storage_fqdn   = azurerm_storage_account.files.primary_file_host
  }))
}
