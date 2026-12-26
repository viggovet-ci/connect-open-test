# Only on a disposable Windows VM in a new standard account.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Baseline,
    [Parameter(Mandatory)][string]$Feed,
    [Parameter(Mandatory)][switch]$DisposableAccount
)
$ErrorActionPreference = 'Stop'
$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
$principal = [Security.Principal.WindowsPrincipal]::new($identity)
if (!$DisposableAccount -or $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw 'Use a disposable non-elevated Windows account'
}
$programs = Join-Path $env:LOCALAPPDATA 'Programs'
function Find-ConnectApp {
    if (Test-Path -LiteralPath $programs) {
        Get-ChildItem -LiteralPath $programs -Recurse -Filter 'viggoVet Connect.exe' -File
    }
}
if ((Find-ConnectApp) -or (Get-Process 'viggoVet Connect' -ErrorAction SilentlyContinue)) {
    throw 'Connect already present. Restore the clean snapshot.'
}
$old = Join-Path $Baseline 'viggoVet Connect Setup 0.1.8.exe'
$manifest = Get-Content -LiteralPath (Join-Path $Feed 'latest.yml') -Raw
if ($manifest -notmatch '(?m)^version: (\d+\.\d+\.\d+)\s*$') { throw 'Missing version' }
$version = $Matches[1]
if ([version]$version -le [version]'0.1.8') { throw 'Need a newer signed test build' }
$name = "viggoVet Connect Setup $version.exe"
$candidate = Join-Path $Feed $name
$executables = @(Get-ChildItem -LiteralPath $Feed -Recurse -File -Filter '*.exe')
if ($executables.Count -ne 1 -or $executables[0].Name -cne $name -or
    ($manifest -split '\r?\n') -cnotcontains "path: $name" -or
    ($manifest -split '\r?\n') -cnotcontains "  - url: $name") {
    throw 'Use only the original quiet installer feed'
}
& "$PSScriptRoot/verify.ps1" -Files @($old, $candidate)
$setup = Start-Process -FilePath $old -ArgumentList '/S' -Wait -PassThru
if ($setup.ExitCode -ne 0) { throw 'Baseline installation failed' }
$app = @(Find-ConnectApp)
if ($app.Count -ne 1 -or $app[0].VersionInfo.ProductVersion -notmatch '^0\.1\.8(\.|$)') {
    throw 'Expected exactly one installed 0.1.8'
}
$binary = $app[0].FullName
$remove = Join-Path $app[0].DirectoryName 'Uninstall viggoVet Connect.exe'
& "$PSScriptRoot/verify.ps1" -Files @($binary, $remove)
& node "$PSScriptRoot/../window/start-entry.mjs" $binary
if ($LASTEXITCODE -ne 0) { throw 'The start could not be switched on' }
& node "$PSScriptRoot/../../scripts/update-test.mjs" $binary $Feed
if ($LASTEXITCODE -ne 0) { throw 'Update or restart failed' }
& "$PSScriptRoot/verify.ps1" -Files @($binary, $remove)
Write-Output "Update to $version passed. Record separately whether any setup window appeared."
