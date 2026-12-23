# Presses the buttons nobody is there to press on a hosted machine (#2393): "Close" in the finished test window, and in
# the uninstaller's question "Cancel" the first time, "OK" after that. Each window stays visible for three seconds first.
$ErrorActionPreference = 'Stop'
Add-Type @'
using System; using System.Collections.Generic; using System.Runtime.InteropServices; using System.Text;
public static class Dialogs {
    delegate bool Visitor(IntPtr h, IntPtr s);
    [DllImport("user32.dll")] static extern bool EnumWindows(Visitor v, IntPtr s);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] static extern bool IsWindowEnabled(IntPtr h);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowText(IntPtr h, StringBuilder t, int n);
    [DllImport("user32.dll")] static extern IntPtr GetDlgItem(IntPtr h, int id);
    [DllImport("user32.dll")] static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
    static string Text(IntPtr h) { var t = new StringBuilder(256); GetWindowText(h, t, 256); return t.ToString().Replace("&", ""); }
    public static List<IntPtr> Ours() {
        var found = new List<IntPtr>();
        EnumWindows((h, s) => { if (IsWindowVisible(h) && Text(h).StartsWith("viggoVet Connect")) found.Add(h); return true; }, IntPtr.Zero);
        return found;
    }
    public static string Button(IntPtr h, int id) { var b = GetDlgItem(h, id); return b != IntPtr.Zero && IsWindowEnabled(b) ? Text(b) : ""; }
    public static void Press(IntPtr h, int id) { PostMessage(GetDlgItem(h, id), 0x00F5, IntPtr.Zero, IntPtr.Zero); } // BM_CLICK
}
'@
$done = @{}
$questions = 0
while ($true) {
    foreach ($h in [Dialogs]::Ours()) {
        if ($done[$h]) { continue }
        $first = [Dialogs]::Button($h, 1)
        if ($first -eq 'Close') { $id = 1 }
        elseif ($first -eq 'OK' -and [Dialogs]::Button($h, 2) -eq 'Cancel') { $questions++; $id = if ($questions -eq 1) { 2 } else { 1 } }
        else { continue }
        $done[$h] = $true
        $name = [Dialogs]::Button($h, $id)
        Start-Sleep 3
        [Dialogs]::Press($h, $id)
        "$(Get-Date -Format HH:mm:ss) pressed $name"
    }
    Start-Sleep -Milliseconds 200
}
