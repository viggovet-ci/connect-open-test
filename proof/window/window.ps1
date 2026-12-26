# The signed Windows check of connect!51 (installer/README.md, steps 1 to 5) on a fresh hosted machine. This script is the
# administrator: it starts everything as a new standard account "tester", presses the window's buttons, takes the pictures.
param([Parameter(Mandatory)][ValidateSet('window', 'space', 'update')][string]$Scenario)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path "$PSScriptRoot/../..").Path; $out = (New-Item -ItemType Directory -Force "$root/evidence").FullName; $script:n = 0
$refs = @((Get-ChildItem "$PSHOME/ref/*.dll").FullName) + "$PSHOME/System.Drawing.Common.dll" + @((Get-ChildItem "$PSHOME/System.Private.Windows*.dll").FullName)
Add-Type -Path "$PSScriptRoot/Drive.cs" -ReferencedAssemblies $refs
function Say($t) { $l = "$(Get-Date -Format HH:mm:ss.f) $t"; Write-Host $l; Add-Content "$out/steps.txt" $l }
function Must($ok, $t) { if ($ok) { Say "ok: $t" } else { Say "FAIL: $t"; throw $t } }
$secret = ConvertTo-SecureString "$([guid]::NewGuid())aA1!" -AsPlainText -Force
$sid = (New-LocalUser tester -Password $secret).SID.Value; Add-LocalGroupMember -Group Users -Member tester
$cred = [pscredential]::new('tester', $secret); icacls $root /grant 'tester:(OI)(CI)M' /T /Q | Out-Null
$temp = 'C:\Users\tester\AppData\Local\Temp'; $programs = 'C:\Users\tester\AppData\Local\Programs'
function As-Tester($exe, $arguments, $in = $temp) {
    $line = "-NoProfile -File `"$PSScriptRoot\as-tester.ps1`" -Temp `"$in`" -Exe `"$exe`""; if ($arguments) { $line += " -Arguments `" $($arguments -replace '"', '\"')`"" }
    $p = Start-Process pwsh -Credential $cred -LoadUserProfile -WorkingDirectory $root -WindowStyle Hidden -PassThru -ArgumentList $line -RedirectStandardOutput "$out/tester-$($script:n).txt" -RedirectStandardError "$out/tester-$($script:n)-errors.txt"
    $script:n++; $null = $p.Handle; $p
}
$p = As-Tester "$env:WINDIR\System32\whoami.exe" '/groups'; $p.WaitForExit(); Must (!(Select-String -Path "$out/tester-0.txt" -Pattern 'S-1-5-32-544' -Quiet)) 'the account is not an administrator'
$null = As-Tester "$env:WINDIR\System32\ping.exe" '-n 3600 localhost'   # keeps the account signed in, so that its registry stays readable
$install = (Get-ChildItem "$root/feed/viggoVet Connect Install *.exe").FullName
$app = { Get-ChildItem $programs -Recurse -File -Filter 'viggoVet Connect.exe' -ErrorAction SilentlyContinue | Select-Object -First 1 }
function Picture($h, $name) { $f = "$out/$($script:tag)-$name.png"; Say "picture $($script:tag)-${name}: $([Drive]::Picture($h, $f))" }
# Follows the window until one of the wanted buttons can be pressed; a picture of every page on the way. No process for a removal: Windows' uninstaller starts a copy of itself and ends at once.
function Page($p, $button, $seconds = 240) {
    $end = (Get-Date).AddSeconds($seconds); $last = ''
    while ((Get-Date) -lt $end) {
        $odd = [Drive]::Others(); if ($odd) { Say "FAIL: another window: $($odd -join '; ')"; throw 'another window' }
        foreach ($h in [Drive]::Windows()) {
            $t = [Drive]::Title($h)
            if ($t -ne $last) { $last = $t; Say "page: $t"; Must ($t -notmatch '[A-Z]:\\|Nullsoft|NSIS') 'no path and no NSIS line in its text'; Start-Sleep -Milliseconds 60; Picture $h (($t -replace '^viggoVet Connect - |\..*$', '') -replace '\W+', '-') }
            if ([Drive]::Title($h) -ne $last) { continue }
            if ([Drive]::Button($h, 1) -eq $button) { Start-Sleep -Milliseconds 400; return $h }
            if ([Drive]::Button($h, 1)) { Say "FAIL: waiting for '$button', the page offers '$([Drive]::Button($h, 1))'"; throw 'another page' }
        }
        if ($p -and $p.HasExited) { throw "ended with $($p.ExitCode) before '$button'" }
        Start-Sleep -Milliseconds 40
    }
    throw "no '$button' within $seconds s"
}
# Presses and waits until the page has changed or the window is gone.
function Press($h, $id) { $t = [Drive]::Title($h); [Drive]::Press($h, $id); foreach ($i in 1..100) { if ($h -notin [Drive]::Windows() -or [Drive]::Title($h) -ne $t) { return }; Start-Sleep -Milliseconds 50 }; throw "button $id changed nothing on: $t" }
function Ended($p, $code, $what) { Must ($p.WaitForExit(90000)) "$what ended"; Must ($p.ExitCode -eq $code) "$what exit code $($p.ExitCode), expected $code" }
function Clean($where = $temp) { Start-Sleep 2; $left = @(Get-ChildItem $where -Recurse -File -Include ConnectSetup.exe, ConnectWindow.dll -ErrorAction SilentlyContinue); Must (!$left) "no temporary installer or window file left$(if ($left) { ': ' + $left.Name })" }
function Stop-App { Get-Process 'viggoVet Connect' -ErrorAction SilentlyContinue | Stop-Process -Force; Start-Sleep 2 }
function Owners { @(Get-CimInstance Win32_Process -Filter "Name='viggoVet Connect.exe'" | ForEach-Object { (Invoke-CimMethod -InputObject $_ -MethodName GetOwner).User } | Sort-Object -Unique) -join ',' }
function Install($end) {   # Open or Close
    Say "== install, then $end"; $p = As-Tester $install; $h = Page $p 'Open'
    if ($end -eq 'Open') { Press $h 1 } else { Press $h 4 }
    Ended $p 0 'the installer'; $a = & $app; Must ($a) "installed: $($a.VersionInfo.ProductVersion)"; & "$root/proof/installer/verify.ps1" -Files @($a.FullName, "$($a.DirectoryName)\Uninstall viggoVet Connect.exe") | Out-Null; Say 'ok: app and uninstaller are signed by viggoVet Inc.'
    Start-Sleep 12; $o = Owners; Must ($(if ($end -eq 'Open') { $o -eq 'tester' } else { !$o })) "after ${end}, Connect runs for: '$o'"; Clean
}
function Uninstaller {
    $k = Get-ItemProperty "Registry::HKEY_USERS\$sid\Software\Microsoft\Windows\CurrentVersion\Uninstall\*" | Where-Object DisplayName -like 'viggoVet Connect*'
    if ($k.UninstallString -notmatch '^"([^"]+)"\s*(.*)$') { throw 'no uninstall line in Windows Settings' }; $Matches[1], $Matches[2]
}
function Remove($cancelFirst) {
    $exe, $arg = Uninstaller; $a = & $app
    if ($cancelFirst) {
        Say '== removal, Cancel'; $p = As-Tester $exe $arg; $h = Page $null 'Remove'; Must ([Drive]::Button($h, 2) -eq 'Cancel') 'the second button is Cancel'; Must ([Drive]::Focus($h) -eq 2) 'the keyboard stands on Cancel'
        Press $h 2; Must ($p.WaitForExit(60000)) 'the question closed'; Start-Sleep 2; Must ((Test-Path $a.FullName) -and (Test-Path $exe)) 'Connect is still installed'; Clean
    }
    Say '== removal'; $p = As-Tester $exe $arg; $h = Page $null 'Remove'; Press $h 1; $h = Page $null 'Close'
    Must ([Drive]::Title($h) -match 'was removed') 'the window says it was removed'; Press $h 1; Must ($p.WaitForExit(60000)) 'the removal ended'; Start-Sleep 3
    Must (!(& $app) -and !(Test-Path $exe)) 'app and uninstaller are gone'; Must (!(Owners)) 'Connect no longer runs'; Clean
}
function Screen($percent) { Say "screen: $([Drive]::Scale($percent))"; Start-Sleep 3; $script:tag = "$percent" }

try {
    Say "$([Drive]::Size(1200))"; Start-Sleep 2; (New-Object -ComObject Shell.Application).MinimizeAll(); Screen 100
    & "$root/proof/installer/verify.ps1" -Files $install | Out-Null; Say 'ok: the download is signed by viggoVet Inc.'
    [Drawing.Icon]::ExtractAssociatedIcon($install).ToBitmap().Save("$out/icon.png")
    if ($Scenario -eq 'window') {
        Say '== step 1: install, moving, keyboard'; $p = As-Tester $install; $h = Page $p 'Open'
        Must ([Drive]::Focus($h) -eq 1) 'the keyboard stands on Open'; $seen = @(1); foreach ($i in 1..3) { [Drive]::Key($h, 9); Start-Sleep -Milliseconds 300; $seen += [Drive]::Focus($h) }; Say "Tab goes to buttons $($seen -join ', ')"; Must (($seen | Select-Object -Unique).Count -ge 3) 'Tab reaches every button'
        Picture $h 'ready-focus-moved'
        foreach ($s in 150, 200, 100) { Say "screen: $([Drive]::Scale($s))"; Start-Sleep 3; Picture $h "ready-window-changed-to-$s" }
        [Drive]::Press($h, 3); Start-Sleep 1; Must ([Drive]::Minimized($h)) 'minimized'; [Drive]::Restore($h); Start-Sleep 1; Must (![Drive]::Minimized($h)) 'back again'; Picture $h 'ready-restored'
        while ([Drive]::Focus($h) -ne 1) { [Drive]::Key($h, 9); Start-Sleep -Milliseconds 300 }; [Drive]::Key($h, 13)
        Ended $p 0 'the installer (Open by the Enter key)'; Start-Sleep 12; Must ((Owners) -eq 'tester') 'Open started Connect for the standard account'; Clean
        Say '== step 3 begins: Cancel, while Connect runs'; $exe, $arg = Uninstaller; $p = As-Tester $exe $arg; $h = Page $null 'Remove'; Must ([Drive]::Focus($h) -eq 2) 'the keyboard stands on Cancel'; Press $h 2; $null = $p.WaitForExit(60000); Start-Sleep 2; Must ((Test-Path $exe) -and (Owners) -eq 'tester') 'after Cancel Connect is installed and still runs'; Clean
        Say '== step 4: Connect started as administrator'; Stop-App; $a = & $app; $files = { (Get-ChildItem $a.DirectoryName -Recurse -File | Get-FileHash | ForEach-Object { "$($_.Hash) $($_.Path)" } | Sort-Object) -join "`n" }; $before = & $files
        $null = Start-Process $a.FullName -PassThru; Start-Sleep 15; Must ((Owners) -and (Owners) -ne 'tester') 'Connect runs for the administrator'
        $script:tag = 'admin'; $p = As-Tester $exe ("$arg _?=$($a.DirectoryName)").Trim(); $h = Page $p 'Remove'; Press $h 1; $h = Page $p 'Close'; Must ([Drive]::Title($h) -match "Removal didn't finish.*Close Connect") "the window says that the removal didn't finish"; Press $h 1
        Ended $p 1 'the refused removal'; Must ((& $files) -eq $before) 'every installed file is unchanged'; Clean
        Say '== an install over a Connect that runs as administrator'; $script:tag = 'admin-install'; $p = As-Tester $install; try { $h = Page $p 'Try again'; Press $h 2; $null = $p.WaitForExit(60000); Say "ended with $($p.ExitCode)" } catch { Say "NOTE: $_"; foreach ($h in [Drive]::Windows()) { Picture $h 'instead'; Press $h 4 }; $null = $p.WaitForExit(60000) }
        Stop-App; $script:tag = '100'; Remove $false
        foreach ($s in 150, 200) { Screen $s; if ($s -eq 200) { Say "reduced motion: $([Drive]::Animation($false))" }; Install 'Close'; Remove $true }
    }
    if ($Scenario -eq 'space') {
        Say '== step 2: a full disk for the temporary folder'
        "create vdisk file=C:\small.vhd maximum=1500 type=expandable`nselect vdisk file=C:\small.vhd`nattach vdisk`ncreate partition primary`nformat fs=ntfs quick`nassign letter=V" | Set-Content "$root/disk.txt"; diskpart /s "$root/disk.txt" | Out-Null
        $null = New-Item -ItemType Directory V:\temp; icacls V:\ /grant 'tester:(OI)(CI)M' /T /Q | Out-Null; fsutil file createnew V:\filler.bin ((Get-PSDrive V).Free - 40MB) | Out-Null; Say "free on the small disk: $([int]((Get-PSDrive V).Free / 1MB)) MB"
        $p = As-Tester $install '' 'V:\temp'; $h = Page $p 'Try again'; Must ([Drive]::Title($h) -match 'More space needed') 'the window says that space is missing'; Press $h 2; Ended $p 1 'the installer, closed'; Must (!(& $app)) 'nothing was installed'; Clean 'V:\temp'
        foreach ($s in 150, 200) { Screen $s; $p = As-Tester $install '' 'V:\temp'; $h = Page $p 'Try again'; if ($s -eq 150) { Press $h 2; Ended $p 1 'the installer, closed' } }
        Remove-Item V:\filler.bin; Say "free after making room: $([int]((Get-PSDrive V).Free / 1MB)) MB"; Press $h 1; $h = Page $p 'Open'; Press $h 4; Ended $p 0 'the installer after Try again'; Must (& $app) 'installed'; Clean 'V:\temp'; Remove $false
    }
    if ($Scenario -eq 'update') {
        Say '== step 5: the automatic update from 0.1.8, with the start switched on'; $p = As-Tester (Get-Command pwsh).Source "-NoProfile -File $root\proof\installer\update.ps1 -Baseline $root\other -Feed $root\quiet -DisposableAccount"; $shown = 0
        while (!$p.WaitForExit(50)) { if ([Drive]::Windows() -or [Drive]::Others()) { $shown++; foreach ($h in [Drive]::Windows()) { Picture $h "unwanted-$shown" } } }
        Get-ChildItem "$out/tester-2*.txt" | Get-Content | ForEach-Object { Say "  $_" }; Must ($p.ExitCode -eq 0) 'the update and the restart passed'; Must (!$shown) 'no installer or removal window appeared'
        $a = & $app; Say "installed now: $($a.VersionInfo.ProductVersion)"
        Say '== the start entry after the update (this machine cannot sign the account out and in)'
        $run = Get-ItemProperty "Registry::HKEY_USERS\$sid\Software\Microsoft\Windows\CurrentVersion\Run"; $e = @($run.PSObject.Properties | Where-Object { "$($_.Value)" -like '*viggoVet Connect.exe*' })
        Must ($e.Count -eq 1) "exactly one start entry: $($e.Name) = $($e.Value)"; $line = $e[0].Value
        Must ($line.Trim('"') -eq $a.FullName -or $line.StartsWith("`"$($a.FullName)`"")) 'it names the installed file'
        $off = (Get-ItemProperty "Registry::HKEY_USERS\$sid\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run" -ErrorAction SilentlyContinue).($e[0].Name); Must (!$off -or $off[0] % 2 -eq 0) 'Windows has it switched on'
        Stop-App; Must (!(Owners)) 'Connect is closed'; $null = As-Tester $a.FullName; Start-Sleep 15; Must ((Owners) -eq 'tester') 'the file the entry names starts Connect for the account'
        Stop-App; Remove $true
    }
    Say "PASSED: $Scenario"
} catch { $stopped = $true; Say "STOPPED: $_ at line $($_.InvocationInfo.ScriptLineNumber)"; foreach ($h in [Drive]::Windows()) { [Drive]::Picture($h, "$out/at-the-stop.png") } }
finally { foreach ($w in [Drive]::Foreign) { Say "NOTE: a window of another program: $w" } }
if ($stopped) { exit 1 }
