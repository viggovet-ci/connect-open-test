# The open test on Windows (the CTO, 2026-12-18), as scripts/open-test.sh: the installed app must show its window
# within 5 s, signed by its renderer process. Run as the clean user who would open it:
# powershell -File scripts/open-test.ps1 "$env:LOCALAPPDATA\Programs\viggovet-connect\viggoVet Connect.exe"
param([Parameter(Mandatory)][string]$App)
$ErrorActionPreference = 'Stop'
$name = [IO.Path]::GetFileNameWithoutExtension($App)
function Stop-App { Get-Process -Name $name -ErrorAction SilentlyContinue | Stop-Process -Force; Wait-Process -Name $name -ErrorAction SilentlyContinue }
if (Get-Process -Name $name -ErrorAction SilentlyContinue) { throw 'FAIL: the app is already running; quit it first' }
$clock = [Diagnostics.Stopwatch]::StartNew()
Start-Process -FilePath $App
while (-not (Get-CimInstance Win32_Process -Filter "Name = '$name.exe'" | Where-Object CommandLine -like '*--type=renderer*')) {
	if ($clock.Elapsed.TotalSeconds -gt 5) { Stop-App; throw 'FAIL: no window within 5 s' }
	Start-Sleep -Milliseconds 100
}
"opened: window within {0:N1} s" -f $clock.Elapsed.TotalSeconds
Stop-App
