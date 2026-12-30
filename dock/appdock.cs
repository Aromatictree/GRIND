// GRIND's window dock (2026-12-24; many windows since the evening): lays other apps' real windows over the Comms page and
// flips between them. It never re-parents or owns them: Windows closes owned windows together with their owner, so
// closing GRIND would take the apps down with it. This only moves windows, remembers where each was, and puts it back.
// Windows you flipped away from wait right behind GRIND in the same spot, so flipping back is instant.
// Started by appview.gd with GRIND's window handle. One command a line on stdin (pixels, from the top left of GRIND's client area):
//   list                      -> one "win HWND PID GROUP TITLE(base64)" per window, then "end"
//   dock hwnd:N x y w h       -> docked N | none | refused (Windows won't let us: it runs as administrator)
//   rect x y w h | cover 0/1 (a GRIND menu needs the space) | undock (all go back) -> undocked | release N (one goes back) | quit
// It also says: front N (you switched to a waiting window yourself) | loose N (you dragged it away) | small W H | gone N
// GROUP: claude, chatgpt, terminal, browser, game, other.   Build: dock/build.cmd (the C# compiler that comes with Windows).
using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;

static class AppDock {
  [StructLayout(LayoutKind.Sequential)] struct RECT { public int L, T, R, B; }
  [StructLayout(LayoutKind.Sequential)] struct POINT { public int X, Y; }
  [StructLayout(LayoutKind.Sequential)] struct WP { public int length, flags, showCmd; public POINT min, max; public RECT normal; }
  delegate bool EnumProc(IntPtr h, IntPtr l);
  [DllImport("user32")] static extern bool EnumWindows(EnumProc p, IntPtr l);
  [DllImport("user32")] static extern bool IsWindow(IntPtr h);
  [DllImport("user32")] static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32")] static extern bool IsIconic(IntPtr h);
  [DllImport("user32")] static extern bool IsZoomed(IntPtr h);
  [DllImport("user32")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
  [DllImport("user32")] static extern bool GetWindowRect(IntPtr h, out RECT r);
  [DllImport("user32")] static extern bool ClientToScreen(IntPtr h, ref POINT p);
  [DllImport("user32", SetLastError = true)] static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int w, int hh, uint f);
  [DllImport("user32")] static extern bool ShowWindow(IntPtr h, int c);
  [DllImport("user32")] static extern bool GetWindowPlacement(IntPtr h, ref WP p);
  [DllImport("user32")] static extern bool SetWindowPlacement(IntPtr h, ref WP p);
  [DllImport("user32")] static extern IntPtr GetForegroundWindow();
  [DllImport("user32")] static extern IntPtr GetWindow(IntPtr h, uint c);
  [DllImport("user32")] static extern int GetWindowLong(IntPtr h, int i);
  [DllImport("user32")] static extern short GetAsyncKeyState(int k);
  [DllImport("user32", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr h, StringBuilder s, int n);
  [DllImport("user32", CharSet = CharSet.Unicode)] static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
  [DllImport("user32")] static extern bool SetProcessDpiAwarenessContext(IntPtr v);
  [DllImport("dwmapi")] static extern int DwmGetWindowAttribute(IntPtr h, int a, out RECT r, int n);
  [DllImport("dwmapi")] static extern int DwmGetWindowAttribute(IntPtr h, int a, out int r, int n);

  const uint NOSIZE = 1, NOMOVE = 2, NOZORDER = 4, NOACTIVATE = 0x10;
  static readonly IntPtr TOPMOST = new IntPtr(-1), NOTOPMOST = new IntPtr(-2);

  static IntPtr grind, app = IntPtr.Zero;                                       // GRIND, and the window on show
  static readonly Dictionary<IntPtr, WP> before = new Dictionary<IntPtr, WP>();   // every window we moved, and where it was
  static int x, y, w, hgt;                                                       // the spot, inside GRIND's client area
  static RECT put;                                                               // the shown window's rect after our last move
  static bool raised, covered, hidden;
  static int strays, tick;
  // The spot each window was last asked to fill, and how many more looks it gets to land there. Terminals only take sizes
  // in whole letters and some apps have a smallest size, so a window may never match its spot: asking again and again
  // made it redraw 65 times a second while you typed (found by the user, 2026-12-24).
  static readonly Dictionary<IntPtr, RECT> asked = new Dictionary<IntPtr, RECT>();
  static readonly Dictionary<IntPtr, int> looks = new Dictionary<IntPtr, int>();

  static void Say(string s) { Console.Out.WriteLine(s); Console.Out.Flush(); }

  static string Group(IntPtr h, uint pid) {
    var c = new StringBuilder(128); GetClassName(h, c, 128); string cls = c.ToString();
    if (cls == "ConsoleWindowClass" || cls == "CASCADIA_HOSTING_WINDOW_CLASS") return "terminal";
    string p; try { using (var pr = Process.GetProcessById((int)pid)) p = pr.ProcessName.ToLowerInvariant(); } catch { return "other"; }
    if (p == "claude" || p == "chatgpt") return p;
    if (p == "wezterm-gui" || p == "alacritty" || p == "mintty" || p == "hyper") return "terminal";
    if (p == "chrome" || p == "msedge" || p == "firefox" || p == "brave" || p == "opera") return "browser";
    if (p.StartsWith("godot")) return "game";
    return "other";
  }

  // Real windows a person would switch to: what Alt+Tab shows, minus GRIND itself
  static bool Real(IntPtr h) {
    if (h == grind || !IsWindowVisible(h) || GetWindow(h, 4) != IntPtr.Zero || (GetWindowLong(h, -20) & 0x80) != 0) return false;
    int cloaked; if (DwmGetWindowAttribute(h, 14, out cloaked, 4) == 0 && cloaked != 0) return false;
    var c = new StringBuilder(128); GetClassName(h, c, 128); string cls = c.ToString();
    return cls != "Progman" && cls != "WorkerW" && cls != "Shell_TrayWnd";
  }

  static void List() {
    uint mine; GetWindowThreadProcessId(grind, out mine);
    EnumWindows((h, l) => {
      if (!Real(h)) return true;
      uint pid; GetWindowThreadProcessId(h, out pid);
      if (pid == mine) return true;
      var t = new StringBuilder(300); GetWindowText(h, t, 300);
      if (t.Length > 0) Say("win " + h.ToInt64() + " " + pid + " " + Group(h, pid) + " " + Convert.ToBase64String(Encoding.UTF8.GetBytes(t.ToString())));
      return true;
    }, IntPtr.Zero);
    Say("end");
  }

  static bool Same(RECT a, RECT b) { return Math.Abs(a.L - b.L) < 3 && Math.Abs(a.T - b.T) < 3 && Math.Abs(a.R - b.R) < 3 && Math.Abs(a.B - b.B) < 3; }

  // Windows draws invisible resize borders round a window; make the part you see fill the spot
  static bool Place(IntPtr h, bool force) {
    var p = new POINT(); ClientToScreen(grind, ref p);
    RECT o, v; GetWindowRect(h, out o);
    if (DwmGetWindowAttribute(h, 9, out v, 16) != 0) v = o;
    int l = v.L - o.L, t = v.T - o.T, r = o.R - v.R, b = o.B - v.B;
    if (l < 0 || l > 20 || t < 0 || t > 20 || r < 0 || r > 20 || b < 0 || b > 20) l = t = r = b = 0;
    RECT spot; spot.L = p.X + x; spot.T = p.Y + y; spot.R = spot.L + w; spot.B = spot.T + hgt;
    RECT was; if (force || !asked.TryGetValue(h, out was) || !was.Equals(spot)) { asked[h] = spot; looks[h] = 6; }
    if (looks[h] <= 0) return true;   // it has had its chances: leave it in peace
    looks[h]--;
    int nx = p.X + x - l, ny = p.Y + y - t, nw = w + l + r, nh = hgt + t + b;
    bool ok = true;
    if (force || nx != o.L || ny != o.T || nw != o.R - o.L || nh != o.B - o.T) ok = SetWindowPos(h, IntPtr.Zero, nx, ny, nw, nh, NOZORDER | NOACTIVATE);
    if (h == app) GetWindowRect(h, out put);
    return ok;
  }

  static bool OnTop() { return (GetWindowLong(grind, -20) & 8) != 0; }

  static void Raise() {   // above GRIND without taking the keyboard: a plain "to top" is refused for background programs
    SetWindowPos(app, TOPMOST, 0, 0, 0, 0, NOMOVE | NOSIZE | NOACTIVATE);
    if (!OnTop()) SetWindowPos(app, NOTOPMOST, 0, 0, 0, 0, NOMOVE | NOSIZE | NOACTIVATE);   // stays on top only while GRIND does
  }

  static void Lower(IntPtr h) {
    SetWindowPos(h, NOTOPMOST, 0, 0, 0, 0, NOMOVE | NOSIZE | NOACTIVATE);
    if (IsWindow(grind) && !OnTop()) SetWindowPos(h, grind, 0, 0, 0, 0, NOMOVE | NOSIZE | NOACTIVATE);
  }

  static bool Above() {
    for (var h = GetWindow(app, 2); h != IntPtr.Zero; h = GetWindow(h, 2)) if (h == grind) return true;
    return false;
  }

  static void GoHome(IntPtr h) {
    WP b; if (!before.TryGetValue(h, out b)) return;
    before.Remove(h); asked.Remove(h);
    if (!IsWindow(h)) return;
    b.showCmd = b.showCmd == 3 ? 3 : (b.showCmd == 2 ? 7 : 4);   // maximized, minimized or normal, without grabbing the keyboard
    SetWindowPlacement(h, ref b);
    Lower(h);
  }

  static void UndockAll() {
    app = IntPtr.Zero;
    foreach (var h in new List<IntPtr>(before.Keys)) GoHome(h);
  }

  static void Dock(IntPtr h) {
    if (!IsWindow(h) || h == grind) { Say("none"); return; }
    bool fresh = !before.ContainsKey(h);
    if (fresh) { var b = new WP(); b.length = Marshal.SizeOf(b); GetWindowPlacement(h, ref b); before[h] = b; }
    var old = app;
    app = h; strays = 0; covered = false;
    if (IsIconic(h)) ShowWindow(h, 4);
    if (IsZoomed(h)) ShowWindow(h, 1);
    if (!Place(h, true)) {
      app = old; if (fresh) before.Remove(h);
      Say("refused"); return;
    }
    Raise(); raised = true;
    if (old != IntPtr.Zero && old != h && IsWindow(old)) Lower(old);   // it waits behind GRIND
    Say("docked " + h.ToInt64()); Size();
  }

  static void Size() {
    RECT v; if (DwmGetWindowAttribute(app, 9, out v, 16) != 0) return;
    if (v.R - v.L > w + 4 || v.B - v.T > hgt + 4) Say("small " + (v.R - v.L) + " " + (v.B - v.T));
  }

  static IntPtr Handle(string s) { long n; return long.TryParse(s.Replace("hwnd:", ""), out n) ? new IntPtr(n) : IntPtr.Zero; }

  static bool Run(string line) {
    var a = line.Trim().Split(' ');
    if (a[0] == "quit") return false;
    if (a[0] == "list") List();
    else if (a[0] == "undock") { UndockAll(); Say("undocked"); }
    else if (a[0] == "release" && a.Length == 2) { var h = Handle(a[1]); if (h == app) app = IntPtr.Zero; GoHome(h); }
    else if (a[0] == "dock" && a.Length == 6) { x = int.Parse(a[2]); y = int.Parse(a[3]); w = int.Parse(a[4]); hgt = int.Parse(a[5]); Dock(Handle(a[1])); }
    else if (a[0] == "rect" && a.Length == 5) {
      x = int.Parse(a[1]); y = int.Parse(a[2]); w = int.Parse(a[3]); hgt = int.Parse(a[4]);
      if (app != IntPtr.Zero && !IsIconic(grind)) { Place(app, false); Size(); }
    }
    else if (a[0] == "cover" && a.Length == 2) {
      covered = a[1] == "1";
      if (app != IntPtr.Zero && !IsIconic(grind)) { if (covered) Lower(app); else Raise(); }
    }
    return true;
  }

  static int Main(string[] args) {
    SetProcessDpiAwarenessContext(new IntPtr(-4));
    long g; if (args.Length < 1 || !long.TryParse(args[0], out g)) return 2;
    grind = new IntPtr(g);
    if (!IsWindow(grind)) return 3;
    var q = new ConcurrentQueue<string>(); bool eof = false;
    var rd = new Thread(() => { string s; try { while ((s = Console.In.ReadLine()) != null) q.Enqueue(s); } catch { } eof = true; });
    rd.IsBackground = true; rd.Start();
    while (true) {
      string line; bool go = true;
      while (q.TryDequeue(out line)) { try { go = Run(line); } catch (Exception e) { Say("error " + e.GetType().Name); } if (!go) break; }
      if (!go || (eof && q.IsEmpty) || !IsWindow(grind)) { UndockAll(); return 0; }   // GRIND closed, however it closed
      if (before.Count == 0) { hidden = false; Thread.Sleep(40); continue; }
      foreach (var h in new List<IntPtr>(before.Keys)) if (!IsWindow(h)) { before.Remove(h); if (h == app) app = IntPtr.Zero; Say("gone " + h.ToInt64()); }
      if (IsIconic(grind)) {   // they go down and come up together
        if (!hidden) { hidden = true; foreach (var h in before.Keys) ShowWindow(h, 7); }
        Thread.Sleep(60); continue;
      }
      if (hidden) {
        hidden = false;
        foreach (var h in before.Keys) { ShowWindow(h, 4); Place(h, true); if (h != app) Lower(h); }
        if (app != IntPtr.Zero && !covered) Raise();
        continue;
      }
      var fg = GetForegroundWindow();
      if (fg != app && fg != grind && before.ContainsKey(fg)) {   // you switched to a waiting one yourself (Alt+Tab, taskbar)
        var old = app; app = fg; strays = 0; Place(app, true);
        if (old != IntPtr.Zero && IsWindow(old)) Lower(old);
        Say("front " + app.ToInt64());
      }
      if (++tick % 20 == 0) foreach (var h in before.Keys) if (h != app && !IsIconic(h)) Place(h, false);   // the waiting ones keep up with GRIND
      if (app == IntPtr.Zero) { Thread.Sleep(20); continue; }
      RECT now; GetWindowRect(app, out now);
      int still; if (looks.TryGetValue(app, out still) && still > 0) put = now;   // still landing
      if (Math.Abs(now.L - put.L) < 3 && Math.Abs(now.T - put.T) < 3) put = now;   // it changed its own size (a zoom, a new font): fine
      if (!Same(now, put) || IsIconic(app) || IsZoomed(app)) {   // someone else moved it: you, unless it settles back
        if ((GetAsyncKeyState(1) & 0x8000) == 0 && ++strays > 12) { var h = app; app = IntPtr.Zero; before.Remove(h); Say("loose " + h.ToInt64()); continue; }
      } else { strays = 0; Place(app, false); }
      bool front = fg == grind;
      if (!covered && front && (!raised || !Above())) Raise();
      raised = front;
      Thread.Sleep(12);
    }
  }
}
