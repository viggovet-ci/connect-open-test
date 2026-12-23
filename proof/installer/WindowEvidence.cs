// Clean interactive Windows test desktop only. Capture visible Connect windows
// during a named test step, never the whole desktop or a background session.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Imaging;
using System.IO;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;
using System.Threading;

public sealed class WindowEvidence : IDisposable {
    delegate bool Visitor(IntPtr handle, IntPtr state);
    [StructLayout(LayoutKind.Sequential)]
    struct Bounds { public int Left, Top, Right, Bottom; }
    [DllImport("user32.dll")] static extern bool EnumWindows(Visitor visit, IntPtr state);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr handle);
    [DllImport("user32.dll")] static extern bool IsIconic(IntPtr handle);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr handle, out int pid);
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr handle, out Bounds bounds);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    static extern int GetWindowText(IntPtr handle, StringBuilder title, int size);

    readonly string directory;
    readonly Stopwatch clock = Stopwatch.StartNew();
    readonly Dictionary<IntPtr, string> last = new Dictionary<IntPtr, string>();
    readonly Timer timer;
    readonly object gate = new object();
    bool closed;
    public int Images { get; private set; }
    public int SetupImages { get; private set; }
    public int Samples { get; private set; }
    public string Failure { get; private set; }

    public WindowEvidence(string path) {
        directory = Directory.CreateDirectory(path).FullName;
        timer = new Timer(Sample, null, 0, 150);
    }

    void Sample(object state) {
        if (!Monitor.TryEnter(gate)) return;
        try {
            if (closed || Failure != null) return;
            if (clock.Elapsed.TotalMinutes > 12 || Images >= 400)
                throw new Exception("Capture limit reached. Repeat on a fresh snapshot.");
            if (!EnumWindows(Capture, IntPtr.Zero)) throw new Exception("Cannot enumerate windows.");
            Samples++;
        } catch (Exception e) { Failure = e.Message; }
        finally { Monitor.Exit(gate); }
    }

    bool Capture(IntPtr handle, IntPtr state) {
        try {
            if (!IsWindowVisible(handle) || IsIconic(handle)) return true;
            GetWindowThreadProcessId(handle, out int pid);
            string name;
            try { using (var p = Process.GetProcessById(pid)) name = p.ProcessName; }
            catch (ArgumentException) { return true; } // closed during this sample
            bool app = name == "viggoVet Connect";
            bool setup = name == "ManualProof" || name == "ConnectSetup" ||
                name == "Uninstall viggoVet Connect" || name.StartsWith("viggoVet Connect Setup ");
            if (!app && !setup) {
                // The updater renames setup and NSIS runs the uninstaller from a temporary copy.
                var title = new StringBuilder(256);
                GetWindowText(handle, title, title.Capacity);
                if (!title.ToString().StartsWith("viggoVet Connect", StringComparison.OrdinalIgnoreCase)) return true;
            }
            if (!GetWindowRect(handle, out Bounds r)) return true;
            int w = r.Right - r.Left, h = r.Bottom - r.Top;
            if (w < 2 || h < 2) return true;
            using (var bitmap = new Bitmap(w, h))
            using (var buffer = new MemoryStream()) {
                using (var g = Graphics.FromImage(bitmap))
                    g.CopyFromScreen(r.Left, r.Top, 0, 0, bitmap.Size);
                bitmap.Save(buffer, ImageFormat.Png);
                byte[] bytes = buffer.ToArray();
                string hash = Convert.ToHexString(SHA256.HashData(bytes));
                if (last.TryGetValue(handle, out var previous) && previous == hash) return true;
                last[handle] = hash;
                var kind = app ? "app" : "setup";
                File.WriteAllBytes(Path.Combine(directory, $"{Images:D3}-{clock.ElapsedMilliseconds:D7}ms-{kind}.png"), bytes);
                if (!app) SetupImages++;
                Images++;
            }
        } catch (Exception e) { Failure = e.Message; return false; }
        return true;
    }

    public void Dispose() {
        lock (gate) { closed = true; timer.Dispose(); }
    }
}
