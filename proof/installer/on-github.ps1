# Runs one script as a new standard account on GitHub's hosted Windows, whose own account is an administrator (#2393).
# click.ps1 presses the buttons meanwhile. Usage: on-github.ps1 <script.ps1> [its parameters as one string]
param([Parameter(Mandatory)][string]$Script, [string]$Parameters = '')
$ErrorActionPreference = 'Stop'
$here = (Resolve-Path "$PSScriptRoot/../..").Path
$secret = ConvertTo-SecureString "$([guid]::NewGuid())aA1!" -AsPlainText -Force
New-LocalUser tester -Password $secret | Out-Null
Add-LocalGroupMember -Group Users -Member tester
icacls $here /grant 'tester:(OI)(CI)M' /T /Q | Out-Null
(New-Object -ComObject Shell.Application).MinimizeAll()

# The new account's own folders: a process started for another account can still carry the caller's.
@"
`$p = 'C:\Users\tester'
`$env:USERPROFILE = `$p; `$env:APPDATA = "`$p\AppData\Roaming"; `$env:LOCALAPPDATA = "`$p\AppData\Local"
`$env:TEMP = `$env:TMP = "`$p\AppData\Local\Temp"
Set-Location '$here'
`$clicks = Start-Process pwsh -ArgumentList '-NoProfile', '-File', '$PSScriptRoot\click.ps1' -RedirectStandardOutput '$here\clicks.txt' -RedirectStandardError '$here\clicks-errors.txt' -WindowStyle Hidden -PassThru
try { & '$Script' $Parameters; `$code = 0 } catch { "FAIL: `$_"; `$code = 1 } finally { Stop-Process `$clicks -Force -ErrorAction SilentlyContinue }
exit `$code
"@ | Set-Content "$here\as-tester.ps1"
$run = Start-Process pwsh -Credential ([pscredential]::new('tester', $secret)) -LoadUserProfile -WorkingDirectory $here -WindowStyle Hidden -PassThru `
    -ArgumentList '-NoProfile', '-File', "$here\as-tester.ps1" -RedirectStandardOutput "$here\run.txt" -RedirectStandardError "$here\run-errors.txt"
$null = $run.Handle
if (!$run.WaitForExit(15 * 60 * 1000)) { $run.Kill($true); 'FAIL: not finished within 15 minutes' }
Get-Content "$here\run.txt", "$here\run-errors.txt", "$here\clicks.txt", "$here\clicks-errors.txt" -ErrorAction SilentlyContinue
exit $run.ExitCode
