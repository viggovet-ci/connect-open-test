$ErrorActionPreference = 'Stop'
$refs = @((Get-ChildItem "$PSHOME/ref/*.dll").FullName) + "$PSHOME/System.Drawing.Common.dll" + @((Get-ChildItem "$PSHOME/System.Private.Windows*.dll").FullName)
Add-Type -Path "$PSScriptRoot/Drive.cs" -ReferencedAssemblies $refs
[Drive]::Scale(0); [Drive]::Size(1200); Start-Sleep 2
foreach ($s in 150, 200, 100) { [Drive]::Scale($s); Start-Sleep 2 }
[Drive]::Scale(0)
