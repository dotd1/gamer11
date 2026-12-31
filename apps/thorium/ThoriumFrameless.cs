// Hides Thorium's toolbar and tab strip so only the page is visible, like Helium's frameless mode.
//
//   Ctrl+Alt+H          hide / show the toolbar of the active Thorium window
//   mouse to top edge   slide the toolbar in; it leaves again when the mouse does
//   Ctrl+L, Ctrl+T      slide the toolbar in for typing, until Enter, Esc or a click on the page
//
// It only moves and clips the window from outside: no keyboard hook, no injection, no Thorium files changed.
// "--launch [arguments]" starts Thorium too. The helper closes itself once Thorium is no longer running.
// Build: run Build.ps1 in this folder. Set-Shortcuts.ps1 makes the Thorium shortcuts use --launch.

using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;
using System.Windows.Forms;

static class Native
{
    [StructLayout(LayoutKind.Sequential)]
    public struct RECT
    {
        public int L, T, R, B;
        public int W { get { return R - L; } }
        public int H { get { return B - T; } }
    }

    [StructLayout(LayoutKind.Sequential)]
    public struct WINDOWPLACEMENT { public int length, flags, showCmd; public Point min, max; public RECT normal; }

    public delegate bool EnumProc(IntPtr h, IntPtr l);
    public delegate void WinEventProc(IntPtr hook, uint ev, IntPtr h, int obj, int child, uint thread, uint time);

    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetClassName(IntPtr h, StringBuilder s, int n);
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] public static extern bool EnumChildWindows(IntPtr h, EnumProc p, IntPtr l);
    [DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc p, IntPtr l);
    [DllImport("user32.dll")] public static extern bool IsWindow(IntPtr h);
    [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);
    [DllImport("user32.dll")] public static extern bool IsZoomed(IntPtr h);
    [DllImport("user32.dll")] public static extern IntPtr GetWindow(IntPtr h, uint cmd);
    [DllImport("user32.dll")] public static extern int GetWindowLong(IntPtr h, int i);
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int cmd);
    [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int w, int ht, uint flags);
    [DllImport("user32.dll")] public static extern bool GetWindowPlacement(IntPtr h, ref WINDOWPLACEMENT p);
    [DllImport("user32.dll")] public static extern bool SetWindowPlacement(IntPtr h, ref WINDOWPLACEMENT p);
    [DllImport("user32.dll")] public static extern int SetWindowRgn(IntPtr h, IntPtr rgn, bool redraw);
    [DllImport("user32.dll")] public static extern int GetWindowRgnBox(IntPtr h, out RECT r);
    [DllImport("gdi32.dll")] public static extern IntPtr CreateRectRgn(int l, int t, int r, int b);
    [DllImport("user32.dll")] public static extern bool RegisterHotKey(IntPtr h, int id, uint mod, uint vk);
    [DllImport("user32.dll")] public static extern bool UnregisterHotKey(IntPtr h, int id);
    [DllImport("user32.dll")] public static extern short GetAsyncKeyState(int vk);
    [DllImport("user32.dll")] public static extern IntPtr SetWinEventHook(uint min, uint max, IntPtr mod, WinEventProc p, uint pid, uint tid, uint flags);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern uint RegisterWindowMessage(string s);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr FindWindow(string cls, string title);
    [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
    [DllImport("dwmapi.dll")] public static extern int DwmGetWindowAttribute(IntPtr h, int a, out RECT r, int size);
}

class HiddenWindow
{
    public IntPtr Handle;
    public Native.WINDOWPLACEMENT Original;
    public Native.RECT Area;           // the part of the screen the page fills
    public int Left, Top, Right, Bottom; // browser interface around the page
    public int Border;                 // invisible resize border
    public bool Shown, ShownByKey;
    public int Refused;               // times in a row Thorium threw the clipping away
    public bool NoClip { get { return Refused >= 2; } }
    public DateTime Since = DateTime.MinValue; // how long the mouse has asked for a change
    public DateTime Changed = DateTime.MinValue;
}

class FramelessForm : Form
{
    const string Title = "ThoriumFramelessHelper";
    const string Browser = "thorium";
    static readonly string BrowserPath = Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), @"Thorium\Application\thorium.exe");
    const int HotkeyId = 1;
    // No z-order change, no activation, and no size check: Windows would otherwise cap the height
    // at about one screen, which is too small to push the toolbar out on the largest monitor.
    const uint NoZOrderNoActivate = 0x0414;
    static readonly uint ToggleMessage = Native.RegisterWindowMessage("ThoriumFrameless.Toggle");

    readonly Dictionary<IntPtr, HiddenWindow> windows = new Dictionary<IntPtr, HiddenWindow>();
    readonly System.Windows.Forms.Timer timer = new System.Windows.Forms.Timer { Interval = 40 };
    readonly System.Windows.Forms.Timer exitTimer = new System.Windows.Forms.Timer { Interval = 3000 };
    int missing; // checks in a row without Thorium
    readonly NotifyIcon tray = new NotifyIcon();
    readonly Native.WinEventProc onForeground;
    bool hotkey;

    [STAThread]
    static void Main(string[] args)
    {
        Native.SetProcessDPIAware();
        // "--toggle [window handle]" asks the running helper to toggle a window.
        if (args.Length > 0 && args[0] == "--toggle")
        {
            long handle = 0;
            if (args.Length > 1) long.TryParse(args[1], out handle);
            Native.PostMessage(Native.FindWindow(null, Title), ToggleMessage, new IntPtr(handle), IntPtr.Zero);
            return;
        }
        if (args.Length > 0 && args[0] == "--launch")
        {
            // Pass the rest of the command line on exactly as it was written.
            string line = Environment.CommandLine;
            string rest = line.Substring(line.IndexOf("--launch", StringComparison.Ordinal) + 8).Trim();
            Process.Start(new ProcessStartInfo(BrowserPath, rest)
            {
                UseShellExecute = false,
                WorkingDirectory = Path.GetDirectoryName(BrowserPath)
            });
        }
        bool first;
        using (new Mutex(true, "ThoriumFrameless", out first))
        {
            if (first) Application.Run(new FramelessForm());
        }
    }

    FramelessForm()
    {
        Text = Title;
        ShowInTaskbar = false;
        FormBorderStyle = FormBorderStyle.None;
        CreateHandle(); // never shown, only receives messages

        var menu = new ContextMenuStrip();
        menu.Items.Add("Ctrl+Alt+H hides or shows Thorium's toolbar").Enabled = false;
        menu.Items.Add("Exit", null, delegate { Quit(); });
        tray.Icon = SystemIcons.Application;
        tray.Text = "Thorium frameless";
        tray.ContextMenuStrip = menu;
        tray.Visible = true;

        timer.Tick += delegate { Tick(); };
        onForeground = delegate { ForegroundChanged(); };
        Native.SetWinEventHook(3, 3, IntPtr.Zero, onForeground, 0, 0, 0);
        Application.ApplicationExit += delegate { RestoreAll(); };
        exitTimer.Tick += delegate { ExitWithBrowser(); };
        exitTimer.Start();
        ForegroundChanged();
    }

    // Two misses in a row, so a browser restart does not close the helper.
    void ExitWithBrowser()
    {
        var running = Process.GetProcessesByName(Browser);
        missing = running.Length > 0 ? 0 : missing + 1;
        foreach (var p in running) p.Dispose();
        if (missing >= 2) Quit();
    }

    protected override void SetVisibleCore(bool value) { base.SetVisibleCore(false); }

    protected override void WndProc(ref Message m)
    {
        if (m.Msg == 0x0312 && m.WParam.ToInt32() == HotkeyId) Toggle(Native.GetForegroundWindow());
        else if (m.Msg == ToggleMessage) Toggle(m.WParam == IntPtr.Zero ? Native.GetForegroundWindow() : m.WParam);
        else if (m.Msg == 0x0011 || m.Msg == 0x0010) { Quit(); m.Result = new IntPtr(1); return; } // sign-out, close
        base.WndProc(ref m);
    }

    void Quit()
    {
        RestoreAll();
        tray.Visible = false;
        Application.Exit();
    }

    void RestoreAll()
    {
        foreach (var w in new List<HiddenWindow>(windows.Values)) Restore(w);
    }

    // ---------- which windows ----------
    static bool IsThorium(IntPtr h)
    {
        var name = new StringBuilder(64);
        Native.GetClassName(h, name, 64);
        if (name.ToString() != "Chrome_WidgetWin_1") return false;
        uint pid;
        Native.GetWindowThreadProcessId(h, out pid);
        try { using (var p = Process.GetProcessById((int)pid)) return p.ProcessName == Browser; }
        catch (Exception) { return false; }
    }

    // The hotkey exists only while Thorium is active, and polling runs only for a hidden, active window.
    void ForegroundChanged()
    {
        IntPtr h = Native.GetForegroundWindow();
        bool thorium = IsThorium(h);
        if (thorium && !hotkey) hotkey = Native.RegisterHotKey(Handle, HotkeyId, 0x4003, (uint)Keys.H);
        if (!thorium && hotkey) { Native.UnregisterHotKey(Handle, HotkeyId); hotkey = false; }
        timer.Enabled = thorium && windows.Count > 0;
    }

    // ---------- hide and restore ----------
    static bool PageRect(IntPtr h, out Native.RECT page)
    {
        var best = new Native.RECT();
        Native.EnumChildWindows(h, delegate(IntPtr child, IntPtr l)
        {
            var name = new StringBuilder(64);
            Native.GetClassName(child, name, 64);
            Native.RECT r;
            if (name.ToString() == "Chrome_RenderWidgetHostHWND" && Native.IsWindowVisible(child)
                && Native.GetWindowRect(child, out r) && (long)r.W * r.H > (long)best.W * best.H) best = r;
            return true;
        }, IntPtr.Zero);
        page = best;
        return best.W > 100 && best.H > 100;
    }

    static bool IsFullscreen(IntPtr h) { return (Native.GetWindowLong(h, -16) & 0x00040000) == 0; } // no sizing frame

    void Toggle(IntPtr h)
    {
        HiddenWindow w;
        if (windows.TryGetValue(h, out w)) { Restore(w); return; }
        if (!IsThorium(h) || Native.IsIconic(h) || IsFullscreen(h)) return;

        w = new HiddenWindow { Handle = h };
        w.Original.length = Marshal.SizeOf(typeof(Native.WINDOWPLACEMENT));
        Native.GetWindowPlacement(h, ref w.Original);

        Native.RECT outer, page;
        if (Native.IsZoomed(h))
        {
            var work = Screen.FromHandle(h).WorkingArea;
            w.Area = new Native.RECT { L = work.Left, T = work.Top, R = work.Right, B = work.Bottom };
            Native.ShowWindow(h, 9);
            Native.SetWindowPos(h, IntPtr.Zero, work.Left, work.Top, work.Width, work.Height, NoZOrderNoActivate);
        }
        else Native.DwmGetWindowAttribute(h, 9, out w.Area, 16);

        Thread.Sleep(250); // let Thorium lay itself out before measuring
        Native.RECT visible;
        if (!PageRect(h, out page) || !Native.GetWindowRect(h, out outer)
            || Native.DwmGetWindowAttribute(h, 9, out visible, 16) != 0)
        {
            Native.SetWindowPlacement(h, ref w.Original);
            return;
        }
        w.Left = page.L - outer.L;
        w.Top = page.T - outer.T;
        w.Right = outer.R - page.R;
        w.Bottom = outer.B - page.B;
        w.Border = visible.L - outer.L;
        windows[h] = w;
        Place(w);
        ForegroundChanged();
    }

    void Restore(HiddenWindow w)
    {
        windows.Remove(w.Handle);
        if (Native.IsWindow(w.Handle))
        {
            Native.SetWindowRgn(w.Handle, IntPtr.Zero, true);
            Native.SetWindowPlacement(w.Handle, ref w.Original);
        }
        timer.Enabled = timer.Enabled && windows.Count > 0;
    }

    // Hidden: the interface lies outside Area. Shown: the window slides in and fits the width of Area.
    static void Place(HiddenWindow w)
    {
        // Once a window has been fullscreen, Thorium drops any clipping. Then keep the side tabs in view
        // if they would otherwise land on another monitor.
        bool keepLeft = w.Shown || (w.NoClip && OnAnyScreen(w.Area.L - w.Left, w.Area.T, w.Left - w.Border, w.Area.H));
        int x = keepLeft ? w.Area.L - w.Border : w.Area.L - w.Left;
        int y = w.Shown ? w.Area.T : w.Area.T - w.Top;
        int width = keepLeft ? w.Area.W + 2 * w.Border : w.Area.W + w.Left + w.Right; // keeps the close button in view
        int height = w.Area.H + w.Bottom + (w.Shown && w.NoClip ? 0 : w.Top);

        Native.RECT now;
        Native.GetWindowRect(w.Handle, out now);
        if (now.L != x || now.T != y || now.W != width || now.H != height)
            Native.SetWindowPos(w.Handle, IntPtr.Zero, x, y, width, height, NoZOrderNoActivate);

        // Clip to Area, or the hidden part would appear on a neighbouring monitor.
        int l = w.Area.L - x, t = w.Area.T - y;
        Native.RECT box;
        int kind = Native.GetWindowRgnBox(w.Handle, out box);
        if (kind != 0) w.Refused = 0;
        if (w.NoClip) return;
        if (kind == 0 || box.L != l || box.T != t || box.W != w.Area.W || box.H != w.Area.H)
        {
            Native.SetWindowRgn(w.Handle, Native.CreateRectRgn(l, t, l + w.Area.W, t + w.Area.H), true);
            if (Native.GetWindowRgnBox(w.Handle, out box) != 0) return;
            w.Refused++;
            if (w.NoClip) Place(w);
        }
    }

    static bool OnAnyScreen(int x, int y, int width, int height)
    {
        var area = new Rectangle(x, y, width, height);
        foreach (var screen in Screen.AllScreens) if (screen.Bounds.IntersectsWith(area)) return true;
        return false;
    }

    static void Show(HiddenWindow w, bool show, bool byKey)
    {
        w.Shown = show;
        w.ShownByKey = byKey;
        w.Since = DateTime.MinValue;
        w.Changed = DateTime.UtcNow;
        Place(w);
    }

    // ---------- behaviour ----------
    static bool Down(Keys key) { return (Native.GetAsyncKeyState((int)key) & 0x8000) != 0; }

    // Menus, address suggestions and extension popups are separate windows owned by the browser window.
    static bool HasPopup(IntPtr owner)
    {
        bool found = false;
        Native.EnumWindows(delegate(IntPtr h, IntPtr l)
        {
            Native.RECT r;
            if (Native.GetWindow(h, 4) == owner && Native.IsWindowVisible(h)
                && Native.GetWindowRect(h, out r) && r.W > 40 && r.H > 40) found = true;
            return !found;
        }, IntPtr.Zero);
        return found;
    }

    static bool HeldFor(HiddenWindow w, int ms)
    {
        if (w.Since == DateTime.MinValue) w.Since = DateTime.UtcNow;
        return (DateTime.UtcNow - w.Since).TotalMilliseconds >= ms;
    }

    void Tick()
    {
        foreach (var dead in new List<IntPtr>(windows.Keys)) if (!Native.IsWindow(dead)) windows.Remove(dead);
        HiddenWindow w;
        if (!windows.TryGetValue(Native.GetForegroundWindow(), out w)) return;
        if (Native.IsIconic(w.Handle)) return;
        if (IsFullscreen(w.Handle)) // F11 or a fullscreen video
        {
            Native.RECT box;
            if (Native.GetWindowRgnBox(w.Handle, out box) != 0) Native.SetWindowRgn(w.Handle, IntPtr.Zero, true);
            return;
        }
        if (Native.IsZoomed(w.Handle)) // maximised by hand: back to a normal window
        {
            Native.SetWindowRgn(w.Handle, IntPtr.Zero, true);
            windows.Remove(w.Handle);
            return;
        }

        Point mouse = Cursor.Position;
        bool inArea = mouse.X >= w.Area.L && mouse.X < w.Area.R && mouse.Y >= w.Area.T && mouse.Y < w.Area.B;
        bool pressed = Down(Keys.LButton) || Down(Keys.RButton);

        if (!w.Shown)
        {
            if (Down(Keys.ControlKey) && !Down(Keys.Menu) && (Down(Keys.L) || Down(Keys.T))) Show(w, true, true);
            else if (inArea && mouse.Y <= w.Area.T + 1 && !pressed) { if (HeldFor(w, 120)) Show(w, true, false); }
            else w.Since = DateTime.MinValue;
        }
        else
        {
            bool overInterface = inArea && (mouse.Y < w.Area.T + w.Top || mouse.X < w.Area.L + w.Left - w.Border);
            if (w.ShownByKey)
            {
                if (Down(Keys.Enter) || Down(Keys.Escape) || (pressed && !overInterface && !HasPopup(w.Handle))) Show(w, false, false);
            }
            else if (overInterface || pressed || HasPopup(w.Handle)) w.Since = DateTime.MinValue;
            else if (HeldFor(w, 250)) Show(w, false, false);
        }

        // The interface can change size, for example when tabs expand or the bookmarks bar is turned off.
        Native.RECT page, outer;
        if ((DateTime.UtcNow - w.Changed).TotalMilliseconds > 500 && !pressed
            && PageRect(w.Handle, out page) && Native.GetWindowRect(w.Handle, out outer))
        {
            int left = page.L - outer.L, top = page.T - outer.T;
            if ((left != w.Left || top != w.Top) && left >= 0 && top >= 0 && left < 600 && top < 300)
            {
                w.Left = left;
                w.Top = top;
            }
            w.Changed = DateTime.UtcNow; // checked twice a second
            Place(w);
        }
    }
}
