param([string]$Setup)
$ErrorActionPreference = 'Stop'
"account $([Security.Principal.WindowsIdentity]::GetCurrent().Name) interactive $([Environment]::UserInteractive) session $((Get-Process -Id $PID).SessionId) pwsh $($PSVersionTable.PSVersion) node $(node -v) openssl $((Get-Command openssl).Source)"
$refs = @((Get-ChildItem "$PSHOME/ref/*.dll").FullName) + "$PSHOME/System.Drawing.Common.dll" + @((Get-ChildItem "$PSHOME/System.Private.Windows*.dll").FullName)
Add-Type -Path "$PWD/proof/installer/WindowEvidence.cs" -ReferencedAssemblies $refs
$p = Start-Process $Setup -ArgumentList '/S' -Wait -PassThru; "setup $($p.ExitCode)"
$app = Get-ChildItem "$env:LOCALAPPDATA\Programs" -Recurse -Filter 'viggoVet Connect.exe' -File; "app $($app.FullName)"
$remove = Join-Path $app.DirectoryName 'Uninstall viggoVet Connect.exe'
foreach ($step in 'cancel-removal', 'remove') {
  $o = [WindowEvidence]::new("$PWD\build\evidence-try\$step")
  $p = Start-Process $remove -Wait -PassThru; Start-Sleep 1; $o.Dispose()
  "$step exit $($p.ExitCode) samples $($o.Samples) images $($o.Images) error '$($o.Failure)' app there $(Test-Path $app.FullName)"
}
