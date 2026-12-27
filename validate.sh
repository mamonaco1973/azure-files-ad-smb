#!/bin/bash
# ==============================================================================
# validate.sh — prove domain users reach Azure Files with Kerberos, not a key
# ------------------------------------------------------------------------------
# Signs in as two domain users on each client VM, mounts the share, and tries
# the same three things. No storage key is used anywhere in this script.
#
#   edavis   group us:    writes to projects, reads payroll
#   akumar   group india: reads projects, can't write there or open payroll
#
# Every check prints PASS or FAIL. All of them run even if one fails.
# ==============================================================================

set -euo pipefail

cd "$(dirname "$0")"
source ./lab-common.sh

TOTAL=18
N=0
FAILED=0

# check TITLE GOT WANT: passes if GOT matches the pattern WANT.
check() {
  N=$((N + 1))
  printf '%2d. %-58s' "${N}" "$1"
  # shellcheck disable=SC2053  # WANT is a pattern on purpose
  if [[ "$2" == $3 ]]; then
    echo "PASS"
  else
    echo "FAIL"
    echo "    got: ${2:-nothing}"
    FAILED=$((FAILED + 1))
  fi
}

RG=$(dir_out resource_group 2>/dev/null || true)
SA=$(srv_out storage_account 2>/dev/null || true)
if [[ -z "${RG}" || -z "${SA}" ]]; then
  echo "ERROR: Nothing is built. Run ./apply.sh first." >&2
  exit 1
fi
FQDN=$(srv_out storage_fqdn)
SHARE=$(srv_out share_name)
IP=$(srv_out endpoint_ip)
NETBIOS=$(dir_out netbios)
REALM=$(dir_out realm)
EDAVIS=$(login_password edavis)
AKUMAR=$(login_password akumar)

# ==============================================================================
# COLLECT
# ------------------------------------------------------------------------------
# The two VMs and Azure are asked at the same time: a Run Command takes half
# a minute or more, and none of them depends on another.
# ==============================================================================

echo "NOTE: Signing in as edavis and akumar on both client VMs."

tmp=$(mktemp -d)
trap 'rm -rf "${tmp}"' EXIT
blanks=("FQDN=${FQDN}" "SHARE=${SHARE}" "NETBIOS=${NETBIOS}"
  "EDAVIS=${EDAVIS}" "AKUMAR=${AKUMAR}")

windows_run "$(fill check-windows.ps1 "${blanks[@]}")" > "${tmp}/win" &
linux_run "${RG}" "$(srv_out linux_vm)" \
  "$(fill check-linux.sh "${blanks[@]}")" > "${tmp}/lin" &
linux_run "$(dir_out dc_resource_group)" "$(dir_out dc_vm_name)" \
  "samba-tool computer show ${SA}" > "${tmp}/dc" &
az storage account show -g "${RG}" -n "${SA}" -o json > "${tmp}/sa" &
wait

win() { sed -n "s/^$1=//p" "${tmp}/win" | tr -d '\r'; }
lin() { sed -n "s/^$1=//p" "${tmp}/lin"; }
sa() { jq -r "$1" "${tmp}/sa"; }
ad='.azureFilesIdentityBasedAuthentication'

echo ""
echo "============================================================"
echo "Azure Files with Samba AD - Validation Output"
echo "============================================================"
echo ""

# ==============================================================================
# THE STORAGE ACCOUNT AND ITS DOMAIN IDENTITY
# ==============================================================================

check "Storage account: AD DS sign-in on, no public access" \
  "$(sa "${ad}.directoryServiceOptions + \" \" + .publicNetworkAccess")" \
  "AD Disabled"
check "Samba DC has its computer account, AES tickets only" \
  "$(sed -n 's/^\(servicePrincipalName\|msDS-SupportedEncryptionTypes\): //p' \
    "${tmp}/dc" | sort | paste -sd' ')" \
  "24 cifs/${FQDN}"
sid=$(sed -n 's/^objectSid: //p' "${tmp}/dc")
check "Azure and Samba agree on the account's SID" \
  "$(sa "${ad}.activeDirectoryProperties.azureStorageSid")" "${sid:-missing}"

# ==============================================================================
# WINDOWS CLIENT
# ==============================================================================

check "Windows: ${FQDN%%.*} resolves to ${IP}" "$(win dns)" "${IP}"
check "Windows: edavis maps the share, no key" "$(win edavis.mount)" "OK"
check "Windows: edavis holds an AES-256 Kerberos ticket for it" \
  "$(win edavis.ticket) $(win edavis.etype)" "cifs/${FQDN} AES-256*"
check "Windows: edavis writes to projects" "$(win edavis.write)" "OK*"
check "Windows: akumar maps the share, no key" "$(win akumar.mount)" "OK"
check "Windows: akumar reads projects" "$(win akumar.read)" "OK Hello*"
check "Windows: akumar can't write to projects" "$(win akumar.write)" "DENIED"
check "Windows: akumar can't open payroll" "$(win akumar.payroll)" "DENIED"

# ==============================================================================
# LINUX CLIENT
# ==============================================================================

check "Linux: ${FQDN%%.*} resolves to ${IP}" "$(lin dns)" "${IP}"
check "Linux: edavis mounts with sec=krb5" \
  "$(lin edavis.mount) $(lin edavis.sec)" "OK sec=krb5"
check "Linux: edavis holds an AES-256 Kerberos ticket for it" \
  "$(lin edavis.ticket) $(lin edavis.etype)" "cifs/${FQDN}@${REALM} aes256*"
check "Linux: edavis writes to projects" "$(lin edavis.write)" "OK*"
check "Linux: akumar reads projects" "$(lin akumar.read)" "OK Hello*"
check "Linux: akumar can't write to projects" "$(lin akumar.write)" "DENIED"
check "Linux: akumar can't open payroll" "$(lin akumar.payroll)" "DENIED"

# ==============================================================================
# SUMMARY
# ==============================================================================

echo ""
# A sign-in that never got as far as the share explains the failures above.
grep -h "^[a-z]*\.task=ERROR" "${tmp}/win" || true
if [[ ${FAILED} -gt 0 || ${N} -ne ${TOTAL} ]]; then
  echo "ERROR: ${FAILED} of ${N} checks failed (expected ${TOTAL} checks)." >&2
  exit 1
fi

echo "Share:           \\\\${FQDN}\\${SHARE}"
echo "Windows (RDP):   $(srv_out windows_host)"
echo "Linux (SSH):     $(srv_out linux_host)"
echo "Sign in as:      ${NETBIOS}\\edavis or ${NETBIOS}\\akumar"
echo "Passwords:       Key Vault $(dir_out vault_name), <user>-credentials"
echo ""
echo "All ${TOTAL} checks passed."
