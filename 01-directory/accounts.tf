# ==============================================================================
# FILE: accounts.tf
# ------------------------------------------------------------------------------
# Passwords, generated here and kept in a Key Vault for people to look up:
#
#   Admin      domain administrator (joins the two client VMs)
#   edavis     group us:    may write to the "projects" folder
#   akumar     group india: may only read it
#   jsmith, rpatel   Domain Admins, there for the DC side of the lab
#   sysadmin   local account on the DC and on the client VMs
# ==============================================================================

locals {
  users = toset(["jsmith", "edavis", "rpatel", "akumar", "sysadmin"])

  # The mini-AD module rejects an admin password that starts with a dash,
  # and random_password can't pin the first character.
  admin_password = "A${random_password.admin.result}"

  logins = merge(
    { admin = { username = "Admin@${var.dns_zone}", password = local.admin_password } },
    { for u in local.users : u => {
      username = u == "sysadmin" ? u : "${u}@${var.dns_zone}"
      password = random_password.user[u].result
    } }
  )
}

resource "random_password" "admin" {
  length           = 24
  override_special = "-_"
  min_numeric      = 1
  min_upper        = 1
  min_lower        = 1
}

# Specials limited to ones that survive a shell and an RDP client.
resource "random_password" "user" {
  for_each         = local.users
  length           = 20
  override_special = "-_"
  min_numeric      = 1
  min_upper        = 1
  min_lower        = 1
  min_special      = 1
}

# ==============================================================================
# KEY VAULT
# ==============================================================================

resource "random_string" "vault" {
  length  = 8
  special = false
  upper   = false
}

resource "azurerm_key_vault" "lab" {
  name                       = "files-ad-${random_string.vault.result}"
  resource_group_name        = azurerm_resource_group.lab.name
  location                   = azurerm_resource_group.lab.location
  sku_name                   = "standard"
  tenant_id                  = data.azurerm_client_config.current.tenant_id
  purge_protection_enabled   = false
  rbac_authorization_enabled = true
  tags                       = local.tags
}

resource "azurerm_role_assignment" "vault" {
  scope                = azurerm_key_vault.lab.id
  role_definition_name = "Key Vault Secrets Officer"
  principal_id         = data.azurerm_client_config.current.object_id
}

resource "azurerm_key_vault_secret" "login" {
  for_each     = toset(concat(["admin"], tolist(local.users)))
  name         = "${each.key}-credentials"
  value        = jsonencode(local.logins[each.key])
  content_type = "application/json"
  key_vault_id = azurerm_key_vault.lab.id
  depends_on   = [azurerm_role_assignment.vault]
}
