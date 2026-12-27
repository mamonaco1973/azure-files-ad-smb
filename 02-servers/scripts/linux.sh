#!/bin/bash
# ==============================================================================
# linux.sh — first boot of the Linux client
#
# Joins the VM to the Samba domain and installs what a Kerberos SMB mount
# needs. Writes /root/client-ready when done. Log: /root/userdata.log
# ==============================================================================

set -euo pipefail
exec >> /root/userdata.log 2>&1

export DEBIAN_FRONTEND=noninteractive
echo "krb5-config krb5-config/default_realm string ${realm}" | debconf-set-selections

for _ in $(seq 1 10); do
  apt-get update && apt-get install -y realmd sssd-ad sssd-tools libnss-sss \
    libpam-sss adcli packagekit krb5-user cifs-utils keyutils && break
  sleep 15
done

# ------------------------------------------------------------------------------
# Kerberos
# ------------------------------------------------------------------------------
# The storage name is a CNAME to <account>.privatelink.file.core.windows.net.
# Tickets must be asked for under the name the DC knows, not the CNAME's
# target, so name canonicalization is off.
# ------------------------------------------------------------------------------

cat > /etc/krb5.conf <<EOF
[libdefaults]
  default_realm = ${realm}
  dns_lookup_realm = false
  dns_lookup_kdc = true
  dns_canonicalize_hostname = false
  rdns = false
  default_ccache_name = FILE:/tmp/krb5cc_%%{uid}

[domain_realm]
  .${dns_zone} = ${realm}
  ${dns_zone} = ${realm}
  ${storage_fqdn} = ${realm}
EOF

# ------------------------------------------------------------------------------
# Domain join
# ------------------------------------------------------------------------------
# Bare "Admin": realmd on 26.04 mishandles the DOMAIN\user form.
# ------------------------------------------------------------------------------

for _ in $(seq 1 20); do
  echo '${admin_password}' | realm join -U Admin '${dns_zone}' --verbose && break
  sleep 15
done
realm list | grep -q '${dns_zone}'

sed -i -e 's/use_fully_qualified_names = True/use_fully_qualified_names = False/' \
  -e 's/ldap_id_mapping = True/ldap_id_mapping = False/' \
  -e 's|fallback_homedir = .*|fallback_homedir = /home/%u|' /etc/sssd/sssd.conf

# One predictable ticket cache per user, where mount.cifs looks for it.
sed -i '/^\[domain\//a krb5_ccname_template = FILE:/tmp/krb5cc_%U' /etc/sssd/sssd.conf

pam-auth-update --enable mkhomedir
systemctl restart sssd

echo '%linux-admins ALL=(ALL) NOPASSWD:ALL' > /etc/sudoers.d/10-linux-admins

# Azure's image turns password logins off for everyone but its own user.
echo 'PasswordAuthentication yes' > /etc/ssh/sshd_config.d/01-ad-logins.conf
systemctl restart ssh

mkdir -p /mnt/shared
touch /root/client-ready
