// Test helper for the Connect installer window (#2393): finds it, reads and presses its buttons, takes its picture, and sets the screen's size and scale.
using System; using System.Collections.Generic; using System.Drawing; using System.Drawing.Imaging; using System.Runtime.InteropServices; using System.Text;
public static class Drive {
    delegate bool Visitor(IntPtr h, IntPtr s);
    [StructLayout(LayoutKind.Sequential)] public struct Rect { public int Left, Top, Right, Bottom; }
    [StructLayout(LayoutKind.Sequential)] struct Gui { public int size, flags; public IntPtr active, focus, capture, menu, move, caret; public Rect r; }
    [DllImport("user32.dll")] static extern bool EnumWindows(Visitor v, IntPtr s);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] static extern bool IsWindowEnabled(IntPtr h);
    [DllImport("user32.dll")] static extern bool IsIconic(IntPtr h);
    [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr h, int how);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowText(IntPtr h, StringBuilder t, int n);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr h, StringBuilder t, int n);
    [DllImport("user32.dll")] static extern IntPtr GetDlgItem(IntPtr h, int id);
    [DllImport("user32.dll")] static extern int GetDlgCtrlID(IntPtr h);
    [DllImport("user32.dll")] static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out Rect r);
    [DllImport("user32.dll")] static extern uint GetDpiForWindow(IntPtr h);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out int pid);
    [DllImport("user32.dll")] static extern bool GetGUIThreadInfo(uint thread, ref Gui g);
    [DllImport("user32.dll")] static extern IntPtr SetThreadDpiAwarenessContext(IntPtr c);
    [DllImport("user32.dll")] static extern bool SystemParametersInfo(uint action, uint p, IntPtr v, uint how);
    static string Text(IntPtr h) { var t = new StringBuilder(512); GetWindowText(h, t, 512); return t.ToString(); }
    public static IntPtr[] Windows() {
        var all = new List<IntPtr>();
        EnumWindows((h, s) => { var c = new StringBuilder(64); GetClassName(h, c, 64); if (IsWindowVisible(h) && c.ToString() == "ConnectSetupWindow") all.Add(h); return true; }, IntPtr.Zero);
        return all.ToArray();
    }
    // Every other visible top-level window that belongs to an installer or shows Connect's name.
    public static readonly HashSet<string> Foreign = new HashSet<string>();   // windows of other programs: noted, not a fault
    static string Program(IntPtr h) { GetWindowThreadProcessId(h, out int pid); try { return System.Diagnostics.Process.GetProcessById(pid).MainModule.FileName; } catch { return ""; } }
    public static string[] Others() {
        var all = new List<string>();
        EnumWindows((h, s) => { var c = new StringBuilder(64); GetClassName(h, c, 64); var t = Text(h);
            if (IsWindowVisible(h) && c.ToString() != "ConnectSetupWindow" && !c.ToString().StartsWith("Chrome_") && (c.ToString() == "#32770" || t.StartsWith("viggoVet"))) { var f = Program(h); var l = f + ": " + c + ": " + t;
                if (f == "" || t.StartsWith("viggoVet") || f.Contains("viggoVet") || f.Contains("Connect") || f.Contains("tester")) all.Add(l); else Foreign.Add(l); } return true; }, IntPtr.Zero);
        return all.ToArray();
    }
    public static string Title(IntPtr h) { return Text(h); }
    public static string Button(IntPtr h, int id) { var b = GetDlgItem(h, id); return b != IntPtr.Zero && IsWindowVisible(b) && IsWindowEnabled(b) ? Text(b) : ""; }
    public static void Press(IntPtr h, int id) { PostMessage(GetDlgItem(h, id), 0x00F5, IntPtr.Zero, IntPtr.Zero); }
    public static void Key(IntPtr h, int key) { var b = Focused(h); PostMessage(b, 0x0100, (IntPtr)key, IntPtr.Zero); PostMessage(b, 0x0101, (IntPtr)key, IntPtr.Zero); }
    static IntPtr Focused(IntPtr h) { var g = new Gui(); g.size = Marshal.SizeOf(g); return GetGUIThreadInfo(GetWindowThreadProcessId(h, out int pid), ref g) ? g.focus : IntPtr.Zero; }
    public static int Focus(IntPtr h) { var f = Focused(h); return f == IntPtr.Zero ? 0 : GetDlgCtrlID(f); }
    public static bool Minimized(IntPtr h) { return IsIconic(h); }
    public static void Restore(IntPtr h) { ShowWindow(h, 9); }
    public static bool Animation(bool on) { return SystemParametersInfo(0x1043, 0, (IntPtr)(on ? 1 : 0), 3); }
    public static string Picture(IntPtr h, string file) {
        var old = SetThreadDpiAwarenessContext((IntPtr)(-4));
        try {
            GetWindowRect(h, out Rect r); int w = r.Right - r.Left, t = r.Bottom - r.Top;
            using (var b = new Bitmap(w, t)) { using (var g = Graphics.FromImage(b)) g.CopyFromScreen(r.Left, r.Top, 0, 0, b.Size); b.Save(file, ImageFormat.Png); }
            return w + "x" + t + " at " + GetDpiForWindow(h) + " dpi";
        } finally { SetThreadDpiAwarenessContext(old); }
    }

    [DllImport("user32.dll")] static extern int GetDisplayConfigBufferSizes(uint f, out uint p, out uint m);
    [DllImport("user32.dll")] static extern int QueryDisplayConfig(uint f, ref uint p, byte[] paths, ref uint m, byte[] modes, IntPtr t);
    [DllImport("user32.dll")] static extern int DisplayConfigGetDeviceInfo(int[] packet);
    [DllImport("user32.dll")] static extern int DisplayConfigSetDeviceInfo(int[] packet);
    static readonly int[] Steps = { 100, 125, 150, 175, 200, 225, 250, 300, 350, 400, 450, 500 };
    // The scale as Windows' own Settings page sets it. Returns what is possible and what is set.
    public static string Scale(int percent) {
        int e = GetDisplayConfigBufferSizes(2, out uint p, out uint m); if (e != 0) return "no display paths, error " + e;
        var paths = new byte[p * 72]; var modes = new byte[m * 64];
        e = QueryDisplayConfig(2, ref p, paths, ref m, modes, IntPtr.Zero); if (e != 0 || p == 0) return "no display path, error " + e;
        int low = BitConverter.ToInt32(paths, 0), high = BitConverter.ToInt32(paths, 4), id = BitConverter.ToInt32(paths, 8);
        var get = new[] { -3, 32, low, high, id, 0, 0, 0 }; e = DisplayConfigGetDeviceInfo(get); if (e != 0) return "scale can't be read, error " + e;
        int own = -get[5], max = get[7]; string was = "possible " + Steps[0] + " to " + Steps[Math.Min(own + max, 11)] + ", was " + Steps[own + get[6]];
        if (percent > 0) { e = DisplayConfigSetDeviceInfo(new[] { -4, 24, low, high, id, Array.IndexOf(Steps, percent) - own }); was += ", set " + percent + ": " + (e == 0 ? "done" : "error " + e); }
        return was;
    }
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)] struct Mode {
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string name; public short v, d, size, extra; public int fields, x, y, orientation, output; public short color, duplex, yres, tt, collate;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string form; public short log; public int bits, width, height, flags, freq, a, b, c, e, f, g, h, i; }
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern bool EnumDisplaySettings(string d, int n, ref Mode m);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int ChangeDisplaySettings(ref Mode m, int f);
    public static string Size(int minHeight) {
        var best = new Mode(); var m = new Mode(); m.size = (short)Marshal.SizeOf(typeof(Mode)); var seen = new SortedSet<string>();
        for (int n = 0; EnumDisplaySettings(null, n, ref m); n++) { seen.Add(m.width + "x" + m.height); if (m.bits == 32 && m.height > best.height && (best.height < minHeight)) best = m; }
        best.fields = 0x40000 | 0x80000 | 0x100000; int r = ChangeDisplaySettings(ref best, 0);
        return "sizes " + string.Join(" ", seen) + "; chosen " + best.width + "x" + best.height + ", result " + r;
    }
}
