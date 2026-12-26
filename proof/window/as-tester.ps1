# Runs one program as the standard account with its own folders and passes its exit code on. <temp> is the account's temporary folder.
param([string]$Temp, [string]$Exe, [string]$Arguments)
$p = 'C:\Users\tester'; $env:USERPROFILE = $p; $env:APPDATA = "$p\AppData\Roaming"; $env:LOCALAPPDATA = "$p\AppData\Local"; $env:TEMP = $env:TMP = $Temp
Set-Location $p
$s = @{ FilePath = $Exe; Wait = $true; PassThru = $true }; if ($Arguments) { $s.ArgumentList = $Arguments }
if ($Exe -like '*Install *.exe') { $s.Remove('Wait'); $r = Start-Process @s; $null = $r.Handle; $r.WaitForExit() } else { $r = Start-Process @s }   # not for the app it opens
exit $r.ExitCode
