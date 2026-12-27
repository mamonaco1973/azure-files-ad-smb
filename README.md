# Azure Files with Active Directory, and No Windows Domain Controller

**Azure Files** can check who you are against Active Directory: domain users
map a share with their own sign-in, and NTFS permissions decide what they can
do. No storage account key on any client.

The usual ways to get there are a Windows domain controller or **Entra Domain
Services**. This lab uses neither. Its domain is **Samba 4** on one small
Ubuntu VM, and Azure Files can't tell the difference.

> **Microsoft doesn't support this.** Azure Files supports on-premises AD DS
> on Windows Server, Entra Domain Services and Entra Kerberos. Samba works,
> as this lab proves, but don't open a support ticket about it, and don't put
> production data behind it.

| | |
|---|---|
| Domain | **Samba 4 AD DC** (`MCLOUD`) on a Standard_B1s, no public IP |
| Storage | **Standard** StorageV2 account, one SMB share, public access **off** |
| Network | Private endpoint; clients resolve the share to a **10.0.0.x** address |
| Windows client | Windows Server 2025, domain-joined, `net use` as a domain user |
| Linux client | Ubuntu 26.04, SSSD-joined, `mount -t cifs -o sec=krb5` |
| Permissions | NTFS ACLs on two folders, set with `icacls` |

It uses **Terraform** and a few shell scripts to build, prove and tear down
the lab.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="architecture-dark.svg">
  <img alt="Inside one VNet, a domain-joined Windows Server 2025 VM and an SSSD-joined Ubuntu 26.04 VM each get a Kerberos ticket from a Samba Active Directory domain controller, which has no public IP and goes out through a NAT gateway. The clients present the ticket over SMB 3.1.1 to a private endpoint in front of an Azure Files share with public access off. Azure Files never contacts the domain controller: the only link between them is the Kerberos key kerb1, copied to the domain controller once at setup. A Key Vault keeps the users' passwords for people to look up." src="architecture-light.svg">
</picture>

Regenerate the diagrams with `python make_diagram.py`.

## The hook: Azure Files never talks to the domain controller

It sounds like Azure Files must call the domain controller to check a user.
It doesn't. There is no connection between them, and nowhere to configure one.

1. A user on a client asks the **domain controller** for a ticket to
   `cifs/<account>.file.core.windows.net`.
2. The DC encrypts that ticket with a key made from the password of the
   storage account's **computer account**. The user's SID and group SIDs are
   inside.
3. The client hands the ticket to **Azure Files**, which decrypts it with its
   own copy of the same key and reads the SIDs.
4. Azure Files compares those SIDs with the folder's NTFS permissions.

All Azure needs is a ticket it can open. **Which software made the ticket
doesn't matter**, so a Samba DC does the job.

### See it break

The shared key is the whole relationship, and you can prove it. Change it on
Azure's side only:

```bash
source ./lab-common.sh
az storage account keys renew -g "$(dir_out resource_group)" \
  -n "$(srv_out storage_account)" --key key1 --key-type kerb -o none
```

The DC still hands out tickets, but Azure can't open them. New mounts fail
for every user. On Linux it is immediate:

```
mount error(5): Input/output error
CIFS: VFS: failed to create a new SMB session with Kerberos: -5
```

Windows retries for about a minute first:

```
System error 1396 has occurred.

The target account name is incorrect.
```

A Windows session that already has the share open can keep working: it was
let in before the key changed. Sign out and back in to see the error.

`./join-storage.sh` makes a new key, gives it to both sides, and everything
works again.

## How the pieces fit

1. **Domain controller.** The shared
   [mini-AD module](https://github.com/mamonaco1973/module-azure-mini-ad)
   builds the Samba DC with four users and four groups. It is also the VNet's
   DNS server, and forwards other names to Azure DNS. That is how the share's
   name resolves to the private endpoint.
2. **The storage account's identity.** Microsoft's `AzFilesHybrid` module
   needs Windows and a Windows domain, so `join-storage.sh` does its job by
   hand:
   * Azure generates a Kerberos key, `kerb1`, for the storage account.
   * The DC gets a computer account named after the storage account, with
     `kerb1` as its password, the service name
     `cifs/<account>.file.core.windows.net`, and AES encryption only.
   * The storage account is told the domain's name, GUID and SID, and its own
     SID in that domain.
3. **Share permission.** Azure checks two layers. The first is a share-level
   role, normally given to each user in Entra ID. A Samba domain isn't synced
   to Entra, so the lab sets a **default** for every signed-in user:
   *Storage File Data SMB Share Contributor*.
4. **NTFS permissions.** The second layer is where the real decisions are.
   The Windows VM mounts the share **once with the storage key** to create
   two folders and set their ACLs:

   | Folder | `us` (edavis) | `india` (akumar) |
   |---|---|---|
   | `projects` | read and write | read only |
   | `payroll` | read and write | no access |

## Prerequisites

* [Terraform](https://developer.hashicorp.com/terraform/install) 1.5 or newer.
* The [Azure CLI](https://learn.microsoft.com/cli/azure/install-azure-cli)
  and a service principal in `ARM_CLIENT_ID`, `ARM_CLIENT_SECRET`,
  `ARM_SUBSCRIPTION_ID` and `ARM_TENANT_ID`. It needs **Owner** on the
  subscription, or Contributor plus User Access Administrator, because the lab
  gives itself a Key Vault role.
* `jq` and `curl`.
* Quota for **4 vCPUs of the BS family** in Central US (`location` in
  `01-directory/variables.tf`).

## Download

```bash
git clone https://github.com/mamonaco1973/azure-files-ad-smb.git
cd azure-files-ad-smb
```

## Deploy

```bash
./apply.sh
```

It takes about **18 minutes**. The Windows VM's domain join and restart is
the longest single wait.

RDP and SSH to the two client VMs are open only to the public IP of the
machine that ran `apply.sh`. If yours changes, run it again.

## Validate

`apply.sh` ends with `validate.sh`, and you can run it any time. It signs in
as `edavis` and `akumar` on both clients, mounts the share, and tries the same
things as each. It never uses the storage key. Real output:

```
============================================================
Azure Files with Samba AD - Validation Output
============================================================

 1. Storage account: AD DS sign-in on, no public access       PASS
 2. Samba DC has its computer account, AES tickets only       PASS
 3. Azure and Samba agree on the account's SID                PASS
 4. Windows: smbad26kp3av0 resolves to 10.0.0.6               PASS
 5. Windows: edavis maps the share, no key                    PASS
 6. Windows: edavis holds an AES-256 Kerberos ticket for it   PASS
 7. Windows: edavis writes to projects                        PASS
 8. Windows: akumar maps the share, no key                    PASS
 9. Windows: akumar reads projects                            PASS
10. Windows: akumar can't write to projects                   PASS
11. Windows: akumar can't open payroll                        PASS
12. Linux: smbad26kp3av0 resolves to 10.0.0.6                 PASS
13. Linux: edavis mounts with sec=krb5                        PASS
14. Linux: edavis holds an AES-256 Kerberos ticket for it     PASS
15. Linux: edavis writes to projects                          PASS
16. Linux: akumar reads projects                              PASS
17. Linux: akumar can't write to projects                     PASS
18. Linux: akumar can't open payroll                          PASS

Share:           \\smbad26kp3av0.file.core.windows.net\shared
Windows (RDP):   files-win-26kp3av0.centralus.cloudapp.azure.com
Linux (SSH):     files-linux-26kp3av0.centralus.cloudapp.azure.com
Sign in as:      MCLOUD\edavis or MCLOUD\akumar
Passwords:       Key Vault files-ad-x2grf8xt, <user>-credentials

All 18 checks passed.
```

## Try it yourself

`validate.sh` prints both host names and the Key Vault's name. Get a password:

```bash
source ./lab-common.sh
login_password edavis
```

**Windows.** RDP in as `MCLOUD\edavis`, then in PowerShell:

```
net use Z: \\<account>.file.core.windows.net\shared
klist
```

There is no password prompt. `klist` shows the ticket for
`cifs/<account>.file.core.windows.net`. Do the same as `MCLOUD\akumar`, and
saving a file in `Z:\projects` or opening `Z:\payroll` is refused.

**Linux.** SSH in as `sysadmin`, a local user with `sudo`, and get a ticket as
a domain user:

```
kinit edavis
sudo mount -t cifs //<account>.file.core.windows.net/shared /mnt/shared \
  -o sec=krb5,cruid=$(id -u),uid=$(id -u),gid=$(id -g)
klist
```

`cruid` tells `mount` whose ticket to use. You are still `sysadmin` on the VM,
but Azure Files sees `edavis`.

## Teardown

```bash
./destroy.sh
```

It takes about **5 minutes**. The script then asks Azure whether anything is
left: both resource groups, anything tagged `lab=azure-files-ad-smb`, and the
Key Vault, which Azure otherwise keeps for 90 days after a delete.

## Cost

About **$0.16 an hour** while it is up, or $3.90 a day: list prices, December
2026, Central US.

| Item | Per hour |
|---|---|
| Windows VM, Standard_B2s | $0.058 |
| NAT gateway | $0.045 |
| Two Linux VMs, Standard_B1s | $0.025 |
| Three public IPs | $0.015 |
| Private endpoint | $0.010 |
| Disks, storage, Key Vault, private DNS | ~$0.01 |

Entra Domain Services alone starts at about $0.15 an hour, before any VM.

## Files

| File | What it does |
|---|---|
| `check_env.sh` | Checks the tools, logs the Azure CLI in |
| `apply.sh` | Builds everything, then runs `validate.sh` |
| `join-storage.sh` | Gives the storage account its identity in the Samba domain |
| `validate.sh` | 18 checks, as two domain users on both clients |
| `destroy.sh` | Tears it all down and checks for leftovers |
| `lab-common.sh` | Helpers: Terraform outputs, passwords, Azure Run Command |
| `01-directory/` | VNet, NAT gateway, Key Vault, the Samba DC and its users |
| `02-servers/` | Storage account, private endpoint, Windows and Linux clients |
| `scripts/` | What the scripts above run on the VMs |
| `make_diagram.py` | Draws `architecture-{light,dark}.svg` |

## Notes from building it

* **The computer account's name matters.** Active Directory allows 15
  characters, and the AES key is derived from the name as well as the
  password. The lab keeps the storage account's name to 13 so both sides use
  the same one.
* **Pass `samAccountName` to Azure without the `$`.** Samba stores the account
  as `<account>$`.
* **Kerberos on Linux must not follow the CNAME.** The share's name is an
  alias for `<account>.privatelink.file.core.windows.net`, which the DC has
  never heard of. The lab sets `dns_canonicalize_hostname = false` in
  `/etc/krb5.conf`.
* **Testing as a domain user without a screen.** Azure Run Command runs as
  SYSTEM on Windows, so `validate.sh` uses a scheduled task with the user's
  password. That needs the "log on as a batch job" right, which domain users
  don't have by default.
* **Rotating the key.** Nothing expires it. To change it, run
  `./join-storage.sh` again. Users with an old ticket have to sign in again,
  or run `klist purge`.
