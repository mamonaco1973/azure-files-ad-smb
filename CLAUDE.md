# azure-files-ad-smb

Azure Files SMB with Kerberos sign-in from a Samba 4 domain controller
instead of Windows AD or Entra Domain Services. Microsoft doesn't support
this combination; say so wherever the lab is described.

## Layout

- `check_env.sh`, `apply.sh`, `validate.sh`, `destroy.sh`: the lab's life
- `join-storage.sh`: the storage account's computer account and AD settings
- `lab-common.sh`: Terraform outputs, `fill`, Azure Run Command helpers
- `01-directory/`: network, Key Vault, Samba DC (module-azure-mini-ad)
- `02-servers/`: storage, private endpoint, Windows and Linux clients
- `scripts/`: run on the VMs; `@NAME@` blanks are filled in by `fill`

## Things to know

- Azure Files and the DC never talk. They share one key, kerb1.
- The storage key is used once, in `scripts/setup-windows.ps1`, to set ACLs.
  `validate.sh` must never use it.
- Storage account names stay at 15 characters or fewer.
- Azure reports a Run Command as a success even when a PowerShell script
  throws. Check the script's output, not the exit code.
- The client VMs get no managed identity: any user signed in to a VM can use
  its identity, and Key Vault holds the domain admin's password.
- `admin_cidr` is a home IP. It is a sensitive variable; don't print it.

## House rules

- Comments are at most 80 characters wide and explain why, not what.
- Files and sections open with `# ====` headers, 80 wide.
- Every script uses `set -euo pipefail` and is safe to rerun.
- Azure resources carry the tag `lab = azure-files-ad-smb`. The DC's own
  resource group comes from the module without it; `destroy.sh` checks both.
- Diagrams come from `make_diagram.py`, never ASCII art.
- No personal email addresses anywhere.
