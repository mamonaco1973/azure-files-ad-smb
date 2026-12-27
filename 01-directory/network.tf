# ==============================================================================
# FILE: network.tf
# ------------------------------------------------------------------------------
# One VNet. The domain controller has no public IP and reaches the internet
# through the NAT gateway. The two client VMs sit in the other subnet with
# the storage account's private endpoint.
# ==============================================================================

resource "azurerm_virtual_network" "lab" {
  name                = "files-vnet"
  address_space       = ["10.0.0.0/23"]
  location            = azurerm_resource_group.lab.location
  resource_group_name = azurerm_resource_group.lab.name
  tags                = local.tags

  # The mini-AD module points the VNet's DNS at the DC with its own resource.
  lifecycle {
    ignore_changes = [dns_servers]
  }
}

resource "azurerm_subnet" "vm" {
  name                            = "vm-subnet"
  resource_group_name             = azurerm_resource_group.lab.name
  virtual_network_name            = azurerm_virtual_network.lab.name
  address_prefixes                = ["10.0.0.0/25"]
  default_outbound_access_enabled = false
}

resource "azurerm_subnet" "ad" {
  name                            = "ad-subnet"
  resource_group_name             = azurerm_resource_group.lab.name
  virtual_network_name            = azurerm_virtual_network.lab.name
  address_prefixes                = ["10.0.0.128/25"]
  default_outbound_access_enabled = false
}

# ==============================================================================
# NAT GATEWAY
# ==============================================================================

resource "azurerm_public_ip" "nat" {
  name                = "nat-pip"
  location            = azurerm_resource_group.lab.location
  resource_group_name = azurerm_resource_group.lab.name
  allocation_method   = "Static"
  sku                 = "Standard"
  tags                = local.tags
}

resource "azurerm_nat_gateway" "lab" {
  name                = "files-nat"
  location            = azurerm_resource_group.lab.location
  resource_group_name = azurerm_resource_group.lab.name
  sku_name            = "Standard"
  tags                = local.tags
}

resource "azurerm_nat_gateway_public_ip_association" "lab" {
  nat_gateway_id       = azurerm_nat_gateway.lab.id
  public_ip_address_id = azurerm_public_ip.nat.id
}

resource "azurerm_subnet_nat_gateway_association" "ad" {
  subnet_id      = azurerm_subnet.ad.id
  nat_gateway_id = azurerm_nat_gateway.lab.id
}

# ==============================================================================
# CLIENT SUBNET NSG
# ------------------------------------------------------------------------------
# RDP and SSH from one address only. The module brings the DC's own NSG.
# ==============================================================================

resource "azurerm_network_security_group" "vm" {
  name                = "vm-nsg"
  location            = azurerm_resource_group.lab.location
  resource_group_name = azurerm_resource_group.lab.name
  tags                = local.tags

  security_rule {
    name                       = "Allow-RDP-SSH-Admin"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_ranges    = ["22", "3389"]
    source_address_prefix      = var.admin_cidr
    destination_address_prefix = "*"
  }
}

resource "azurerm_subnet_network_security_group_association" "vm" {
  subnet_id                 = azurerm_subnet.vm.id
  network_security_group_id = azurerm_network_security_group.vm.id
}
