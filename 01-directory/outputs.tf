# ==============================================================================
# FILE: outputs.tf
# ------------------------------------------------------------------------------
# What 02-servers and the scripts need to know about the directory.
# ==============================================================================

output "resource_group" { value = azurerm_resource_group.lab.name }
output "location" { value = azurerm_resource_group.lab.location }
output "vault_name" { value = azurerm_key_vault.lab.name }
output "vnet_id" { value = azurerm_virtual_network.lab.id }
output "vm_subnet_id" { value = azurerm_subnet.vm.id }
output "dns_zone" { value = var.dns_zone }
output "realm" { value = var.realm }
output "netbios" { value = var.netbios }

# The module puts the DC in a resource group of its own.
output "dc_resource_group" { value = module.mini_ad.resource_group_name }
output "dc_vm_name" { value = "mini-ad-dc-${lower(var.netbios)}" }

output "logins" {
  value     = local.logins
  sensitive = true
}
