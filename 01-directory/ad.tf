# ==============================================================================
# FILE: ad.tf
# ------------------------------------------------------------------------------
# The domain controller: Samba 4 on a small Ubuntu VM, from the shared
# mini-AD module. It also becomes the VNet's DNS server, and forwards every
# name outside the domain to Azure DNS (168.63.129.16). That forwarder is
# what lets clients resolve the storage account to its private endpoint.
# ==============================================================================

module "mini_ad" {
  source = "github.com/mamonaco1973/module-azure-mini-ad"

  location          = var.location
  netbios           = var.netbios
  realm             = var.realm
  dns_zone          = var.dns_zone
  user_base_dn      = var.user_base_dn
  vnet_id           = azurerm_virtual_network.lab.id
  subnet_id         = azurerm_subnet.ad.id
  ad_admin_password = local.admin_password
  admin_password    = random_password.user["sysadmin"].result

  users_json = templatefile("${path.module}/scripts/users.json.template", {
    DNS_ZONE     = var.dns_zone
    NETBIOS      = var.netbios
    USER_BASE_DN = var.user_base_dn
    passwords    = { for u, p in random_password.user : u => p.result }
  })

  # The DC installs packages on first boot, so its way out has to work.
  depends_on = [
    azurerm_nat_gateway_public_ip_association.lab,
    azurerm_subnet_nat_gateway_association.ad,
  ]
}
