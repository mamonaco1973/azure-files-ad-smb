#!/bin/bash
# ==============================================================================
# destroy.sh — tear down the Azure Files + Samba AD lab
#
# Terraform owns every Azure resource. The one thing it doesn't know about,
# the storage account's computer account, lives in the DC and goes with it.
# A last check asks Azure, not Terraform, whether anything is left.
# ==============================================================================

set -euo pipefail

cd "$(dirname "$0")"
./check_env.sh > /dev/null
source ./lab-common.sh

echo "NOTE: Destroying the Azure Files + Samba AD lab."

# Names with a random part, noted while the state still has them.
dc_rg=$(dir_out dc_resource_group 2>/dev/null || true)
vault=$(dir_out vault_name 2>/dev/null || true)

for layer in 02-servers 01-directory; do
  terraform -chdir="${layer}" init
  terraform -chdir="${layer}" destroy -auto-approve
done

# ==============================================================================
# VERIFY
# ==============================================================================

echo "NOTE: Checking for anything the lab left behind."

# Fails if Azure can't be asked: no answer must not look like "nothing".
leftovers() {
  local rg out
  for rg in azure-files-ad-smb-rg ${dc_rg}; do
    out=$(az group exists -n "${rg}") || return 1
    [[ "${out}" == "false" ]] || echo "resource group ${rg}"
  done
  az resource list --tag lab=azure-files-ad-smb --query "[].id" -o tsv || return 1
  if [[ -n "${vault}" ]]; then
    az keyvault list-deleted --resource-type vault \
      --query "[?name=='${vault}'].id" -o tsv || return 1
  fi
}

# Azure's tag search lags a delete by a minute or two, so a hit only counts
# if it is still there after a few retries.
left="could not ask Azure"
for _ in $(seq 1 12); do
  left=$(leftovers) || left="could not ask Azure"
  [[ -z "${left}" ]] && break
  sleep 15
done

if [[ -n "${left}" ]]; then
  echo "ERROR: Still present:" >&2
  sed 's/^/       /' <<<"${left}" >&2
  exit 1
fi

echo "NOTE: Nothing left in Azure. Teardown complete."
