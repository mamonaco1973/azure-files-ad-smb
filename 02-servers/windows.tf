# ==============================================================================
# FILE: windows.tf
# ------------------------------------------------------------------------------
# The Windows client. Azure's own domain-join extension joins it to the
# Samba domain and restarts it, so there is no script to host or download.
# ==============================================================================

resource "azurerm_public_ip" "windows" {
  name                = "windows-pip"
  location            = local.location
  resource_group_name = local.rg
  allocation_method   = "Static"
  sku                 = "Standard"
  domain_name_label   = "files-win-${random_string.suffix.result}"
  tags                = local.tags
}

resource "azurerm_network_interface" "windows" {
  name                = "windows-nic"
  location            = local.location
  resource_group_name = local.rg
  tags                = local.tags

  ip_configuration {
    name                          = "internal"
    subnet_id                     = local.dir.vm_subnet_id
    private_ip_address_allocation = "Dynamic"
    public_ip_address_id          = azurerm_public_ip.windows.id
  }
}

resource "azurerm_windows_virtual_machine" "client" {
  name                  = "files-win"
  location              = local.location
  resource_group_name   = local.rg
  size                  = "Standard_B2s"
  admin_username        = "sysadmin"
  admin_password        = local.dir.logins["sysadmin"].password
  network_interface_ids = [azurerm_network_interface.windows.id]
  tags                  = local.tags

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "StandardSSD_LRS"
  }

  source_image_reference {
    publisher = "MicrosoftWindowsServer"
    offer     = "WindowsServer"
    sku       = "2025-datacenter-g2"
    version   = "latest"
  }
}

resource "azurerm_virtual_machine_extension" "join" {
  name                 = "domain-join"
  virtual_machine_id   = azurerm_windows_virtual_machine.client.id
  publisher            = "Microsoft.Compute"
  type                 = "JsonADDomainExtension"
  type_handler_version = "1.3"
  tags                 = local.tags

  # Options 3: join the domain and create the computer account.
  settings = jsonencode({
    Name    = local.dir.dns_zone
    User    = "${local.dir.netbios}\\Admin"
    Restart = "true"
    Options = "3"
  })

  protected_settings = jsonencode({
    Password = local.dir.logins["admin"].password
  })
}
