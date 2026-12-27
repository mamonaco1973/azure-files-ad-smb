#!/bin/bash
# ==============================================================================
# create-computer.sh — runs on the DC, filled in by join-storage.sh
#
# Creates or updates the storage account's computer account, then prints the
# IDs Azure needs.
# ==============================================================================

set -euo pipefail

NAME='@NAME@'
SAM=/var/lib/samba/private/sam.ldb

samba-tool computer show "${NAME}" > /dev/null 2>&1 \
  || samba-tool computer create "${NAME}" \
       --description="Azure Files storage account" \
       --service-principal-name="cifs/@FQDN@" > /dev/null

dn=$(ldbsearch -H "${SAM}" "(sAMAccountName=${NAME}\$)" dn | sed -n 's/^dn: //p')

# 24 = AES-128 + AES-256. Without it the DC may hand out an RC4 ticket.
ldbmodify -H "${SAM}" > /dev/null <<EOF
dn: ${dn}
changetype: modify
replace: msDS-SupportedEncryptionTypes
msDS-SupportedEncryptionTypes: 24
EOF

# Read from stdin, so the key never shows in the process list.
printf '%s\n%s\n' '@KEY@' '@KEY@' \
  | samba-tool user setpassword "${NAME}\$" > /dev/null 2>&1

base=$(ldbsearch -H "${SAM}" -s base -b '' defaultNamingContext \
  | sed -n 's/^defaultNamingContext: //p')
get() { ldbsearch -H "${SAM}" -s base -b "$1" "$2" | sed -n "s/^$2: //p"; }

echo "DOMAIN_GUID=$(get "${base}" objectGUID)"
echo "DOMAIN_SID=$(get "${base}" objectSid)"
echo "STORAGE_SID=$(get "${dn}" objectSid)"
