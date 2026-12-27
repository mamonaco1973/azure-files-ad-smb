# ==============================================================================
# check-windows.ps1 — runs as SYSTEM on the Windows VM, filled in by validate.sh
#
# Maps the share as edavis, then as akumar, and prints what each one could
# do as NAME=VALUE lines. No storage key is involved.
#
# Run Command runs as SYSTEM, which has no Kerberos ticket for either user.
# A scheduled task with the user's password gets a real logon, and so a real
# ticket from the DC, the same as signing in over RDP.
# ==============================================================================

$ErrorActionPreference = 'Stop'
$base = 'C:\ProgramData\files-lab'

$userScript = @'
$me = $env:USERNAME
$root = '\\@FQDN@\@SHARE@'
function Try-It($name, $block) {
    try { "$me.$name=OK $(& $block)" }
    catch [System.UnauthorizedAccessException] { "$me.$name=DENIED" }
    catch { "$me.$name=ERROR $($_.Exception.Message)" }
}
klist purge | Out-Null
$ErrorActionPreference = 'Continue'
$m = net use Z: $root /persistent:no 2>&1 | Out-String
if ($LASTEXITCODE -eq 0) { "$me.mount=OK" } else { "$me.mount=ERROR $($m -replace '\s+', ' ')" }
$ErrorActionPreference = 'Stop'
$t = (klist | Out-String) -split '(?m)^#\d+>' | Where-Object { $_ -match 'Server: cifs/@FQDN@' }
if ($t) {
    "$me.ticket=" + [regex]::Match($t, 'Server: (\S+)').Groups[1].Value
    "$me.etype=" + [regex]::Match($t, 'KerbTicket Encryption Type: (\S+)').Groups[1].Value
}
Try-It 'read'    { Get-Content 'Z:\projects\welcome.txt' }
Try-It 'write'   { [IO.File]::WriteAllText("Z:\projects\$me-windows.txt", "$me was here") }
Try-It 'payroll' { [IO.File]::ReadAllText('Z:\payroll\salaries.txt').Trim() }
cmd /c "net use Z: /delete /y >nul 2>&1"
'@

function Start-AsUser($user, $password) {
    $dir = "$base\$user"
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    icacls $dir /grant "@NETBIOS@\${user}:(OI)(CI)M" | Out-Null
    Remove-Item "$dir\*" -ErrorAction SilentlyContinue
    Set-Content "$dir\run.ps1" $userScript
    # The last thing the task does is write "done": the output file itself
    # exists from the moment the script starts.
    $arg = "-NoProfile -ExecutionPolicy Bypass -Command " +
        "`"& '$dir\run.ps1' *> '$dir\out.txt'; 'x' > '$dir\done'`""
    $action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument $arg
    Register-ScheduledTask -TaskName "files-lab-$user" -Action $action -Force `
        -User "@NETBIOS@\$user" -Password $password | Out-Null
    Start-ScheduledTask -TaskName "files-lab-$user"
}

function Receive-AsUser($user, $deadline) {
    $dir = "$base\$user"
    while (-not (Test-Path "$dir\done") -and (Get-Date) -lt $deadline) {
        Start-Sleep 1
    }
    if (Test-Path "$dir\out.txt") { Get-Content "$dir\out.txt" }
    if (-not (Test-Path "$dir\done")) {
        $r = (Get-ScheduledTaskInfo -TaskName "files-lab-$user").LastTaskResult
        "$user.task=ERROR 0x{0:X}" -f $r
    }
    Unregister-ScheduledTask -TaskName "files-lab-$user" -Confirm:$false
    Remove-Item -Recurse -Force $dir -ErrorAction SilentlyContinue
}

"dns=" + (Resolve-DnsName '@FQDN@' -Type A | Where-Object IPAddress).IPAddress

# Separate logons, so the two can run side by side.
Start-AsUser 'edavis' '@EDAVIS@'
Start-AsUser 'akumar' '@AKUMAR@'
# Usually under 30 seconds. Windows can stall for a minute or more on a server
# that refused it recently, as after the README's "See it break".
$deadline = (Get-Date).AddSeconds(180)
Receive-AsUser 'edavis' $deadline
Receive-AsUser 'akumar' $deadline
