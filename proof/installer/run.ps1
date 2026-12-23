# Run one scenario per fresh, disposable, interactive Windows account.
#Requires -Version 7.4
[CmdletBinding(DefaultParameterSetName='Install')]
param(
    [Parameter(Mandatory, ParameterSetName='Install')][string]$ManualProof,
    [Parameter(Mandatory, ParameterSetName='Update')][string]$Baseline,
    [Parameter(Mandatory)][string]$Feed,
    [Parameter(Mandatory)][switch]$DisposableAccount
)
$ErrorActionPreference = 'Stop'
if (!$IsWindows -or !$DisposableAccount -or ![Environment]::UserInteractive) {
    throw 'Use an interactive disposable Windows test desktop.'
}
$user = [Security.Principal.WindowsIdentity]::GetCurrent()
if ([Security.Principal.WindowsPrincipal]::new($user).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw 'Use a non-elevated account.'
}
$programs = Join-Path $env:LOCALAPPDATA 'Programs'
function Find-InstalledConnect {
    if (Test-Path -LiteralPath $programs) {
        Get-ChildItem -LiteralPath $programs -Recurse -File -Filter 'viggoVet Connect.exe'
    }
}
if ((Find-InstalledConnect) -or (Get-Process 'viggoVet Connect' -ErrorAction SilentlyContinue)) {
    throw 'Connect already present. Restore a clean snapshot.'
}
$manifest = Get-Content -LiteralPath (Join-Path $Feed 'latest.yml') -Raw
if ($manifest -notmatch '(?m)^version: (\d+\.\d+\.\d+)\s*$') { throw 'No candidate version.' }
$version = $Matches[1]
if ([version]$version -le [version]'0.1.11') { throw 'Need a newer signed candidate.' }
$candidate = Join-Path $Feed "viggoVet Connect Setup $version.exe"
& "$PSScriptRoot/verify.ps1" -Files $candidate
if ($manifest -notmatch '(?m)^sha512: (\S+)\s*$') { throw 'No feed digest.' }
$expected = [Convert]::ToHexString([Convert]::FromBase64String($Matches[1]))
if ((Get-FileHash -LiteralPath $candidate -Algorithm SHA512).Hash -ne $expected) { throw 'Feed digest mismatch.' }

if (!('WindowEvidence' -as [type])) {
    $refs = @((Get-ChildItem "$PSHOME/ref/*.dll").FullName) + "$PSHOME/System.Drawing.Common.dll" + @((Get-ChildItem "$PSHOME/System.Private.Windows*.dll").FullName)
    Add-Type -Path "$PSScriptRoot/WindowEvidence.cs" -ReferencedAssemblies $refs
}
$scenario = $PSCmdlet.ParameterSetName
$folder = Join-Path $PSScriptRoot "../../build/evidence-$scenario-$([guid]::NewGuid())"
$root = (New-Item -ItemType Directory -Path $folder).FullName
$log = Join-Path $root 'steps.txt'
Write-Host "Capturing visible Connect windows during each step into $root"
"Scenario $scenario / candidate $version / SHA512 $expected" | Set-Content $log

function Invoke-ObservedStep([string]$Step, [scriptblock]$Action, [switch]$Quiet) {
    $observer = [WindowEvidence]::new((Join-Path $root $Step))
    try {
        & $Action
    } finally {
        $observer.Dispose()
        "$Step samples=$($observer.Samples) images=$($observer.Images) setup=$($observer.SetupImages) error=$($observer.Failure)" |
            Tee-Object -FilePath $log -Append
    }
    if ($observer.Failure -or !$observer.Samples) { throw "Capture failed for $Step" }
    if ($Quiet -and $observer.SetupImages) { throw "Unexpected installation window during $Step" }
    if (!$Quiet -and !$observer.SetupImages) { throw "Missing window picture for $Step" }
}

if ($scenario -eq 'Install') {
    $ManualProof = (Resolve-Path -LiteralPath $ManualProof).Path
    if ([IO.Path]::GetFileName($ManualProof) -cne 'ManualProof.exe') { throw 'Use the original test window.' }
    & "$PSScriptRoot/verify.ps1" -Files $ManualProof
    Invoke-ObservedStep 'guard' {
        foreach ($argument in @('/S', '--updated')) {
            $p = Start-Process -FilePath $ManualProof -ArgumentList $argument -Wait -PassThru
            if ($p.ExitCode -ne 87 -or (Find-InstalledConnect)) { throw 'Manual launch guard failed.' }
        }
    } -Quiet
    Write-Host 'Keep setup in front. Close the completed window after the result is visible.'
    Invoke-ObservedStep 'install' {
        $p = Start-Process -FilePath $ManualProof -Wait -PassThru
        if ($p.ExitCode -ne 0) { throw "Setup exited $($p.ExitCode)" }
    }
    if (Get-ChildItem -Path "$env:TEMP/*/ConnectSetup.exe" -File) { throw 'Temporary installer remains.' }
} else {
    Invoke-ObservedStep 'update' {
        & "$PSScriptRoot/update.ps1" -Baseline $Baseline -Feed $Feed -DisposableAccount
    } -Quiet
}

$app = @(Find-InstalledConnect)
if ($app.Count -ne 1 -or ($app[0].VersionInfo.ProductVersion -split '\.' | Select-Object -First 3) -join '.' -ne $version) {
    throw 'Unexpected installed version.'
}
$binary = $app[0].FullName
$remove = Join-Path $app[0].DirectoryName 'Uninstall viggoVet Connect.exe'
& "$PSScriptRoot/verify.ps1" -Files @($binary, $remove)
"Verified installed version $version and signatures on app and uninstaller" | Add-Content $log
Write-Host 'First removal prompt — leave it visible briefly and click Cancel.'
Invoke-ObservedStep 'cancel-removal' {
    Start-Process -FilePath $remove -Wait
    if (!(Test-Path -LiteralPath $binary) -or !(Test-Path -LiteralPath $remove)) { throw 'Cancellation failed.' }
}
Write-Host 'Second removal prompt — leave it visible briefly and confirm removal.'
Invoke-ObservedStep 'remove' {
    $p = Start-Process -FilePath $remove -Wait -PassThru
    if ($p.ExitCode -ne 0 -or (Test-Path -LiteralPath $binary) -or (Test-Path -LiteralPath $remove)) {
        throw 'Removal failed.'
    }
}
"Completed $scenario and removal. Review screenshots and confirm any prompts observed." | Tee-Object -FilePath $log -Append
