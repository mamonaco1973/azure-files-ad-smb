# ==============================================================================
# setup-windows.ps1 — runs as SYSTEM on the Windows VM, filled in by apply.sh
#
# 1. Lets domain users sign in to this VM.
# 2. Creates the demo folders on the share and sets their NTFS permissions.
#
# Step 2 is the one time the lab uses the storage account key: somebody has
# to own the share before any domain user has rights on it.
# ==============================================================================

$ErrorActionPreference = 'Stop'

# RDP for people. Performance Log Users is the least powerful built-in group
# with the "log on as a batch job" right, which validate.sh needs to sign in
# as a user without a screen.
foreach ($g in 'Remote Desktop Users', 'Performance Log Users') {
    if (-not (Get-LocalGroupMember $g -Member '@NETBIOS@\mcloud-users' `
            -ErrorAction SilentlyContinue)) {
        Add-LocalGroupMember $g -Member '@NETBIOS@\mcloud-users'
    }
}

$root = '\\@FQDN@\@SHARE@'

# Drop any domain-user session to the server first: Windows refuses two sets
# of credentials for one server in one logon session. Through cmd, because
# PowerShell would treat "not connected" as a fatal error.
cmd /c "net use $root /delete /y >nul 2>&1"
net use $root /user:localhost\@SA@ '@KEY@' /persistent:no | Out-Null
if ($LASTEXITCODE -ne 0) { throw "Mount with the storage key failed." }

try {
    # projects: us writes, india reads. payroll: us only.
    foreach ($d in 'projects', 'payroll') {
        New-Item -ItemType Directory -Force -Path "$root\$d" | Out-Null
    }

    # /inheritance:r drops the share's default of Modify for everyone signed
    # in, so what is listed here is all there is.
    icacls "$root\projects" /inheritance:r /grant:r `
        '@NETBIOS@\Domain Admins:(OI)(CI)F' '@NETBIOS@\us:(OI)(CI)M' `
        '@NETBIOS@\india:(OI)(CI)RX' | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "icacls failed on projects." }

    icacls "$root\payroll" /inheritance:r /grant:r `
        '@NETBIOS@\Domain Admins:(OI)(CI)F' '@NETBIOS@\us:(OI)(CI)M' | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "icacls failed on payroll." }

    Set-Content "$root\projects\welcome.txt" 'Hello from the projects folder.'
    Set-Content "$root\payroll\salaries.txt" 'For the us group only.'

    icacls "$root\projects"
    icacls "$root\payroll"
    'ACLS SET'
}
finally {
    cmd /c "net use $root /delete /y >nul 2>&1"
}
