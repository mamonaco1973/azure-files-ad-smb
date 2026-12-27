# ==============================================================================
# FILE: outputs.tf
# ==============================================================================

output "storage_account" { value = azurerm_storage_account.files.name }
output "storage_fqdn" { value = azurerm_storage_account.files.primary_file_host }
output "share_name" { value = azurerm_storage_share.shared.name }
output "windows_vm" { value = azurerm_windows_virtual_machine.client.name }
output "linux_vm" { value = azurerm_linux_virtual_machine.client.name }
output "windows_host" { value = azurerm_public_ip.windows.fqdn }
output "linux_host" { value = azurerm_public_ip.linux.fqdn }

output "endpoint_ip" {
  value = azurerm_private_endpoint.file.private_service_connection[0].private_ip_address
}
