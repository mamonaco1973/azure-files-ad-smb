#!/bin/bash
# ==============================================================================
# check-linux.sh — runs as root on the Linux VM, filled in by validate.sh
#
# Mounts the share as edavis, then as akumar, each with a Kerberos ticket
# from kinit, and prints what each one could do as NAME=VALUE lines.
# ==============================================================================

# No -e: a refused mount or write is a result to report, not a script error.
set -uo pipefail

FQDN='@FQDN@'

try() {
  local name=$1 out
  shift
  if out=$("$@" 2>&1); then
    echo "${name}=OK ${out}"
  elif [[ "${out}" == *"Permission denied"* ]]; then
    echo "${name}=DENIED"
  else
    echo "${name}=ERROR ${out}"
  fi
}

check() {
  local user=$1 pw=$2 mnt cc
  local uid gid
  uid=$(id -u "${user}") && gid=$(id -g "${user}") \
    || { echo "${user}.mount=ERROR no such user"; return; }
  mnt=$(mktemp -d)
  cc=/tmp/krb5cc_${uid}
  as() { runuser -u "${user}" -- env KRB5CCNAME="FILE:${cc}" "$@"; }

  as kdestroy -q 2>/dev/null
  printf '%s' "${pw}" | as kinit "${user}" > /dev/null

  # cruid says whose ticket to use: root does the mounting, edavis signs in.
  if out=$(mount -t cifs "//${FQDN}/@SHARE@" "${mnt}" \
      -o "sec=krb5,cruid=${uid},uid=${uid},gid=${gid},vers=3.1.1" 2>&1); then
    echo "${user}.mount=OK"
    echo "${user}.sec=$(findmnt -no OPTIONS "${mnt}" | grep -o 'sec=[^,]*')"
    echo "${user}.ticket=$(as klist | grep -o "cifs/${FQDN}@.*")"
    echo "${user}.etype=$(as klist -e | grep -A2 "cifs/${FQDN}" \
      | sed -n 's/.*tkt): .*, *//p')"
    try "${user}.read" as cat "${mnt}/projects/welcome.txt"
    try "${user}.write" as bash -c \
      "echo '${user} was here' > '${mnt}/projects/${user}-linux.txt'"
    try "${user}.payroll" as cat "${mnt}/payroll/salaries.txt"
    umount "${mnt}"
  else
    echo "${user}.mount=ERROR ${out//$'\n'/ }"
    dmesg | grep -i cifs | tail -5
  fi
  as kdestroy -q 2>/dev/null
  rmdir "${mnt}"
}

echo "dns=$(getent ahostsv4 "${FQDN}" | awk 'NR == 1 {print $1}')"
check edavis '@EDAVIS@'
check akumar '@AKUMAR@'
