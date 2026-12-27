#!/bin/bash
# ==============================================================================
# join-storage.sh — give the storage account an identity in the Samba domain
# ------------------------------------------------------------------------------
# What Microsoft's AzFilesHybrid module does on a Windows domain, by hand:
#
#   1. Azure generates a Kerberos key (kerb1) for the storage account.
#   2. The DC gets a computer account with that key as its password and the
#      service name cifs/<account>.file.core.windows.net.
#   3. The storage account is told the domain's name, GUID and SIDs.
#
# Azure Files never talks to the DC. The DC encrypts a user's service ticket
# with a key made from that password, Azure Files makes the same key from
# its own copy, and the ticket opens. The user's SIDs are inside.
#
# Safe to run again: it makes a new key and updates the same account.
# ==============================================================================

set -euo pipefail

cd "$(dirname "$0")"
source ./lab-common.sh

RG=$(dir_out resource_group)
SA=$(srv_out storage_account)
FQDN=$(srv_out storage_fqdn)
DC_RG=$(dir_out dc_resource_group)
DC_VM=$(dir_out dc_vm_name)

# ==============================================================================
# 1. THE KERBEROS KEY
# ==============================================================================

echo "NOTE: Generating Kerberos key kerb1 for ${SA}."
az storage account keys renew -g "${RG}" -n "${SA}" --key key1 --key-type kerb \
  -o none
KEY=$(az storage account keys list -g "${RG}" -n "${SA}" \
  --expand-key-type kerb --only-show-errors --query "[?keyName=='kerb1'].value | [0]" -o tsv)
[[ -n "${KEY}" ]] || { echo "ERROR: Azure returned no kerb1 key." >&2; exit 1; }

# ==============================================================================
# 2. THE COMPUTER ACCOUNT
# ==============================================================================

echo "NOTE: Creating computer account ${SA}\$ on the DC."
script=$(fill create-computer.sh "NAME=${SA}" "FQDN=${FQDN}" "KEY=${KEY}")
ids=$(linux_run "${DC_RG}" "${DC_VM}" "${script}")

field() { sed -n "s/^$1=//p" <<<"${ids}"; }
DOMAIN_GUID=$(field DOMAIN_GUID)
DOMAIN_SID=$(field DOMAIN_SID)
STORAGE_SID=$(field STORAGE_SID)
if [[ -z "${DOMAIN_GUID}" || "${STORAGE_SID}" != "${DOMAIN_SID}"-* ]]; then
  echo "ERROR: The DC did not return the account's identity:" >&2
  echo "${ids}" >&2
  exit 1
fi
echo "NOTE: Its SID is ${STORAGE_SID}."

# ==============================================================================
# 3. THE STORAGE ACCOUNT'S SIDE
# ==============================================================================
#
# The default share permission is what lets domain users in at all. It is
# normally given per user in Entra ID, but nothing syncs a Samba domain to
# Entra, so every authenticated user gets it and the NTFS ACLs decide.
# ==============================================================================

echo "NOTE: Turning on AD DS authentication for ${SA}."
az storage account update -g "${RG}" -n "${SA}" -o none \
  --enable-files-adds true \
  --domain-name "$(dir_out dns_zone)" \
  --net-bios-domain-name "$(dir_out netbios)" \
  --forest-name "$(dir_out dns_zone)" \
  --domain-guid "${DOMAIN_GUID}" \
  --domain-sid "${DOMAIN_SID}" \
  --azure-storage-sid "${STORAGE_SID}" \
  --sam-account-name "${SA}" \
  --account-type Computer \
  --default-share-permission StorageFileDataSmbShareContributor

echo "NOTE: ${SA} is a member of $(dir_out netbios)."
