#!/bin/bash
# ==============================================================================
# apply.sh — build the Azure Files + Samba AD lab
#
#   1. 01-directory: VNet, NAT gateway, Key Vault, the mini-AD domain
#      controller with its users and groups.
#   2. 02-servers: the storage account, its private endpoint, and the Windows
#      and Linux clients, both joined to the domain.
#   3. join-storage.sh: the storage account's own identity in the domain.
#   4. NTFS permissions on the share, set once with the storage key.
#
# Then runs validate.sh. Safe to run again.
# ==============================================================================

set -euo pipefail

cd "$(dirname "$0")"
./check_env.sh
source ./lab-common.sh

# RDP and SSH are open to this machine only. Not printed: it is this
# network's address.
my_ip=$(curl -sSf https://checkip.amazonaws.com)
export TF_VAR_admin_cidr="${my_ip}/32"
echo "NOTE: RDP and SSH to the client VMs open to this machine's IP alone."

# ==============================================================================
# PHASE 1: DIRECTORY
# ==============================================================================

echo "NOTE: Phase 1 of 4: network and the mini-AD domain controller."
start=${SECONDS}
terraform -chdir=01-directory init
terraform -chdir=01-directory apply -auto-approve

# The DC reboots at the end of its setup. Ready means it is back up, on its
# second boot or later, with the last user created.
dc_ready() {
  linux_run "$(dir_out dc_resource_group)" "$(dir_out dc_vm_name)" '
    [ "$(journalctl --list-boots --no-pager | grep -c "^ *-\?[0-9]")" -ge 2 ] &&
    systemctl is-active --quiet samba-ad-dc maxids &&
    samba-tool user show akumar > /dev/null && echo READY'
}
wait_for "the domain controller" 30 dc_ready
echo "NOTE: Phase 1 done in $(took "${start}")."

# ==============================================================================
# PHASE 2: STORAGE AND CLIENTS
# ==============================================================================

echo "NOTE: Phase 2 of 4: storage account, private endpoint, client VMs."
start=${SECONDS}
terraform -chdir=02-servers init
terraform -chdir=02-servers apply -auto-approve
echo "NOTE: Phase 2 done in $(took "${start}")."

# ==============================================================================
# PHASE 3: THE STORAGE ACCOUNT JOINS THE DOMAIN
# ==============================================================================

echo "NOTE: Phase 3 of 4: storage account identity in the Samba domain."
start=${SECONDS}
./join-storage.sh
echo "NOTE: Phase 3 done in $(took "${start}")."

# ==============================================================================
# PHASE 4: NTFS PERMISSIONS
# ==============================================================================

echo "NOTE: Phase 4 of 4: folder permissions on the share."
start=${SECONDS}

windows_ready() {
  windows_run "if (Test-ComputerSecureChannel) { 'READY' }"
}
linux_ready() {
  linux_run "$(dir_out resource_group)" "$(srv_out linux_vm)" \
    'test -f /root/client-ready && echo READY'
}
wait_for "the Windows VM to join the domain" 30 windows_ready
wait_for "the Linux VM to join the domain" 40 linux_ready

key=$(az storage account keys list -g "$(dir_out resource_group)" \
  -n "$(srv_out storage_account)" --query "[?keyName=='key1'].value | [0]" -o tsv)
acls=$(windows_run "$(fill setup-windows.ps1 "FQDN=$(srv_out storage_fqdn)" \
  "SHARE=$(srv_out share_name)" "SA=$(srv_out storage_account)" \
  "NETBIOS=$(dir_out netbios)" "KEY=${key}")")
echo "${acls}"
if [[ "${acls}" != *"ACLS SET"* ]]; then
  echo "ERROR: Could not set the folder permissions." >&2
  exit 1
fi
echo "NOTE: Phase 4 done in $(took "${start}")."

# ==============================================================================
# VALIDATE
# ==============================================================================

./validate.sh
