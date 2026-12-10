#!/usr/bin/env python3
"""
affinity_sweep.py - find the best interrupt-affinity CPU for ANY PCI device,
measured with your real game (CS2 Dust2 workshop benchmark) via PresentMon.

Generalizes AutoGpuAffinity: same registry policy, same frametime maths, but
works on any device (NIC, USB controller, NVMe, ...) and uses the benchmark
flow from cs2_automated_benchmarks instead of the lava triangle.

Subcommands (run from an ADMIN prompt):
  list                              show candidate devices + instance IDs
  proc                              unattended PROCESS affinity/priority sweep of cs2.exe
  isolate                           unattended sweep that pins ALL OTHER processes to a few CPUs
  unpin                             emergency: give every process all CPUs again
  limiter-snapshot --name X --cap N save RTSS's current limiter setup (off/async/front/back/reflex)
  limiter                           unattended limiter comparison: RTSS modes vs in-game fps_max
  gpu                               FULLY UNATTENDED GPU sweep: relaunches CS2 per config
  gpuoc                             GPU OVERCLOCK/UNDERVOLT A/B: switches Afterburner profiles (or any
                                    command) between CS2 runs, compares 1% lows + clocks/power/temp
  gpuoc-stress                      FurMark stability pass per profile (crash / driver-reset detection)
  sweep   --device ID --tag nic     automated sweep (default + each CPU); add --relaunch
                                    to also close/relaunch CS2 per config
  apply   --device ID --cpu N       set a policy (+restart) and nothing else
  reset   --device ID               remove the policy
  bench   --group nvme --config cpu3   just benchmark the CURRENT state
  report                            median table + noise verdict per group

Requires: Windows 10/11, Python 3.9+, pynput (pip install pynput), PresentMon.
No other dependencies. F8 aborts a running benchmark; the policy is always
restored to what it was before the sweep.
"""
import argparse
import csv
import json
import math
import os
import hashlib
import shutil
import statistics
import subprocess
import sys
import threading
import time

HERE = os.path.dirname(os.path.abspath(__file__))
RESULTS_DIR = os.path.join(HERE, "results")
RAW_DIR = os.path.join(RESULTS_DIR, "raw")
RUNS_CSV = os.path.join(RESULTS_DIR, "runs.csv")

DEFAULT_COMMAND = "map_workshop 3240880604 de_dust2"
DEFAULT_PRESENTMON = os.path.join(
    HERE, "AutoGpuAffinity", "bin", "PresentMon", "PresentMon-1.10.0-x64.exe"
)

RUN_FIELDS = [
    "group", "config", "run", "timestamp", "frames", "avg_fps", "p1_fps",
    "low1_fps", "low01_fps", "stdev_fps", "max1s_p50_ms", "max1s_p95_ms", "csv",
    "ft_stdev_ms", "ft_p99_ms", "ft_p999_ms", "ft_median_ms",
    "gpu_clock_mhz", "gpu_mem_mhz", "gpu_power_w", "gpu_temp_c",
]

DEFAULT_FURMARK = (r"C:\Users\Administrator\Downloads\FurMark_2.10.2_win64"
                   r"\FurMark_win64\furmark.exe")
DEFAULT_AFTERBURNER = r"C:\Program Files (x86)\MSI Afterburner\MSIAfterburner.exe"
STRESS_CSV = os.path.join(RESULTS_DIR, "stress.csv")

abort = threading.Event()    # makes sleeps raise; cleared at the start of cleanup
stopped = threading.Event()  # stays set: 'user asked to stop everything'


# --------------------------------------------------------------------------
# Frametime statistics (same definitions as AutoGpuAffinity/framerate.py)
# --------------------------------------------------------------------------
class Fps:
    def __init__(self, frametimes):
        self.sorted_ft = sorted(frametimes, reverse=True)  # slowest first
        self.total = sum(frametimes)
        self.length = len(frametimes)
        self.mean = 1000 / (self.total / self.length)

    def lows(self, pct):
        running = 0.0
        for ft in self.sorted_ft:
            running += ft
            if running >= pct / 100 * self.total:
                return 1000 / ft
        return 0.0

    def percentile(self, pct):
        return 1000 / self.sorted_ft[math.ceil(pct / 100 * self.length) - 1]

    def stdev(self):
        if self.length < 2:
            return 0.0
        sq = sum((1000 / ft - self.mean) ** 2 for ft in self.sorted_ft)
        return math.sqrt(sq / (self.length - 1))


def percentile_list(values, pct):
    s = sorted(values)
    return s[min(len(s) - 1, math.ceil(pct / 100 * len(s)) - 1)]


class InvalidRun(RuntimeError):
    """The capture did not contain a real benchmark run (map never reached gameplay)."""


def find_benchmark_window(times, gate, bridge=2):
    """Longest stretch of seconds with >= gate frames each (gaps <= bridge s tolerated).

    Menus (~120 fps) and map loading (<30 fps) fall below the gate, so this
    locates the actual gameplay part of a capture. Returns (start, end) seconds
    or None.
    """
    counts = {}
    for tt in times:
        counts[int(tt)] = counts.get(int(tt), 0) + 1
    if not counts:
        return None
    good = [counts.get(sec, 0) >= gate for sec in range(max(counts) + 1)]
    best = None
    start = end = None
    gap = 0
    for sec, g in enumerate(good + [False] * (bridge + 1)):
        if g:
            if start is None:
                start = sec
            end = sec
            gap = 0
        elif start is not None:
            gap += 1
            if gap > bridge:
                if best is None or end - start > best[1] - best[0]:
                    best = (start, end)
                start = None
                gap = 0
    return (best[0], best[1] + 1) if best else None


def analyze_presentmon_csv(path, gate=None, duration=None):
    """Return metrics dict from a PresentMon CSV (largest swapchain only).

    gate:     frames/second a second must reach to count as benchmark gameplay
    duration: analyze only the first N seconds of the detected gameplay window
    """
    rows = []
    with open(path, encoding="utf-8-sig", newline="") as f:
        for row in csv.DictReader(f):
            rows.append({k.lower(): v for k, v in row.items()})
    if not rows:
        raise RuntimeError("PresentMon CSV is empty (is the game running and presenting?)")

    # keep only the busiest swapchain so overlays don't pollute the data
    counts = {}
    for r in rows:
        counts[r.get("swapchainaddress")] = counts.get(r.get("swapchainaddress"), 0) + 1
    main_chain = max(counts, key=counts.get)
    rows = [r for r in rows if r.get("swapchainaddress") == main_chain]

    ft = [float(r["msbetweenpresents"]) for r in rows]
    t = [float(r["timeinseconds"]) for r in rows]
    if len(ft) < 100:
        raise InvalidRun(f"only {len(ft)} frames captured - benchmark probably did not start")

    bench_start = 0.0
    if gate:
        window = find_benchmark_window(t, gate)
        if window is None:
            raise InvalidRun(f"never reached {gate} fps - the map did not get to gameplay "
                             "(still in menu or loading screen for the whole capture)")
        w_start, w_end = window
        if duration:
            if w_end - w_start < duration - 5:
                raise InvalidRun(f"gameplay lasted only {w_end - w_start}s inside the capture "
                                 f"(need {duration}s) - map loaded too late or ended early")
            w_end = min(w_end, w_start + duration)
        keep = [i for i, tt in enumerate(t) if w_start <= tt < w_end]
        ft = [ft[i] for i in keep]
        t = [t[i] for i in keep]
        bench_start = w_start

    fps = Fps(ft)

    # per-second worst frametime, mirrors VProf's "1s max" columns
    per_sec = {}
    for tt, f in zip(t, ft):
        sec = int(tt)
        per_sec[sec] = max(per_sec.get(sec, 0.0), f)
    maxes = list(per_sec.values())
    if len(maxes) > 2:  # drop partial first/last second
        maxes = [per_sec[k] for k in sorted(per_sec)][1:-1]

    sft = sorted(ft)
    n = len(sft)
    return {
        "ft_stdev_ms": round(statistics.pstdev(ft), 4),
        "ft_p99_ms": round(sft[min(n - 1, math.ceil(0.99 * n) - 1)], 4),
        "ft_p999_ms": round(sft[min(n - 1, math.ceil(0.999 * n) - 1)], 4),
        "ft_median_ms": round(statistics.median(ft), 4),
        "bench_start_s": bench_start,
        "frames": len(ft),
        "avg_fps": round(fps.mean, 2),
        "p1_fps": round(fps.percentile(1), 2),
        "low1_fps": round(fps.lows(1), 2),
        "low01_fps": round(fps.lows(0.1), 2),
        "stdev_fps": round(fps.stdev(), 2),
        "max1s_p50_ms": round(statistics.median(maxes), 3),
        "max1s_p95_ms": round(percentile_list(maxes, 95), 3),
    }


# --------------------------------------------------------------------------
# Results store + report
# --------------------------------------------------------------------------
def append_run(row):
    os.makedirs(RAW_DIR, exist_ok=True)
    if os.path.exists(RUNS_CSV):  # carry older result files forward to the current columns
        with open(RUNS_CSV, encoding="utf-8", newline="") as f:
            rdr = csv.DictReader(f)
            old_fields, old_rows = rdr.fieldnames or [], list(rdr)
        if old_fields != RUN_FIELDS:
            with open(RUNS_CSV, "w", newline="", encoding="utf-8") as f:
                w = csv.DictWriter(f, fieldnames=RUN_FIELDS, extrasaction="ignore", restval="")
                w.writeheader()
                w.writerows(old_rows)
    new = not os.path.exists(RUNS_CSV)
    with open(RUNS_CSV, "a", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=RUN_FIELDS, extrasaction="ignore", restval="")
        if new:
            w.writeheader()
        w.writerow(row)


def load_runs(group=None, since=None):
    """results/runs.csv -> {group: {config: [rows]}}; since = timestamp prefix YYYYMMDD-HHMMSS"""
    groups = {}
    if not os.path.exists(RUNS_CSV):
        return groups
    with open(RUNS_CSV, encoding="utf-8", newline="") as f:
        for r in csv.DictReader(f):
            if group and r["group"] != group:
                continue
            if since and r["timestamp"] < since:
                continue
            groups.setdefault(r["group"], {}).setdefault(r["config"], []).append(r)
    return groups


def summarize(configs):
    """Median/range per config plus a verdict. 'default2' is the end-of-sweep drift check."""
    summary = {}
    for cfg, runs in configs.items():
        g = lambda k: [float(x[k]) for x in runs]
        summary[cfg] = {
            "runs": len(runs),
            "avg": statistics.median(g("avg_fps")),
            "p1": statistics.median(g("p1_fps")),
            "p1_min": min(g("p1_fps")),
            "p1_max": max(g("p1_fps")),
            "low1": statistics.median(g("low1_fps")),
            "low01": statistics.median(g("low01_fps")),
            "p95": statistics.median(g("max1s_p95_ms")),
        }
    drift = summary.pop("default2", None)
    order = sorted(summary, key=lambda c: summary[c]["p1"], reverse=True)
    verdict = {"best": order[0], "kind": "nobase", "gain": 0.0, "pct": 0.0}
    base = summary.get("default")
    if base:
        if order[0] == "default":
            verdict["kind"] = "default_best"
        else:
            b = summary[order[0]]
            # be conservative: if a drift check exists, the baseline range includes it
            base_max = base["p1_max"] if not drift else max(base["p1_max"], drift["p1_max"])
            verdict["gain"] = b["p1"] - base["p1"]
            verdict["pct"] = 100 * verdict["gain"] / base["p1"]
            verdict["kind"] = "clear" if b["p1_min"] > base_max else "noise"
    return summary, drift, order, verdict


def report_gpu_telemetry(configs):
    """Median GPU clock / memory clock / power / peak temp per config (only if telemetry was logged)."""
    rows = {}
    for cfg, runs in configs.items():
        def med(k):
            v = [float(r[k]) for r in runs if r.get(k) not in (None, "")]
            return statistics.median(v) if v else None
        if med("gpu_clock_mhz") is not None:
            rows[cfg] = (med("gpu_clock_mhz"), med("gpu_mem_mhz"), med("gpu_power_w"), med("gpu_temp_c"))
    if not rows:
        return
    print(f"{'GPU telemetry':<14}{'core MHz':>10}{'mem MHz':>10}{'power W':>10}{'max C':>8}")
    for cfg, (c, m, p, t) in rows.items():
        print(f"{cfg:<14}{c:>10.0f}{m:>10.0f}{p:>10.1f}{t:>8.0f}")
    if len(rows) > 1 and len({(round(c / 15), round(m / 50), round(p / 5)) for c, m, p, _ in rows.values()}) == 1:
        print("warning: every config shows the same clocks and power - the profiles may not have "
              "applied (check the Afterburner profile slots / --afterburner path).")
    print()


def cmd_report(args):
    groups = load_runs(args.group, getattr(args, "since", None))
    if not groups:
        print("no results yet (results/runs.csv missing or empty)")
        return 1

    for group, configs in groups.items():
        if group.startswith("limiter"):
            cap = getattr(args, "cap", None)
            if not cap and group.rsplit("-", 1)[-1].isdigit():
                cap = int(group.rsplit("-", 1)[-1])
            report_limiter(group, configs, cap)
            continue
        print(f"\n=== {group} ===")
        print(f"{'config':<12}{'runs':>5}{'avg':>9}{'P1 med':>9}{'P1 min':>9}{'P1 max':>9}"
              f"{'1%low':>9}{'0.1%low':>9}{'1s-max P95 ms':>15}")
        summary, drift, order, verdict = summarize(configs)

        def row(cfg, s):
            print(f"{cfg:<12}{s['runs']:>5}{s['avg']:>9.1f}{s['p1']:>9.1f}{s['p1_min']:>9.1f}"
                  f"{s['p1_max']:>9.1f}{s['low1']:>9.1f}{s['low01']:>9.1f}{s['p95']:>15.2f}")

        for cfg in order:
            row(cfg, summary[cfg])
        if drift:
            row("default2", drift)
        print()

        base = summary.get("default")
        if drift and base:
            d = abs(drift["p1"] - base["p1"])
            print(f"drift check: default before vs after differ by {d:.1f} P1 fps "
                  "- gaps smaller than this are noise.")
        kind = verdict["kind"]
        if kind == "nobase":
            print(f"best by median P1: {verdict['best']} (no 'default' baseline in this group)")
        elif kind == "default_best":
            print("verdict: Windows default is already the best. Leave this device alone.")
        else:
            print(f"best: {verdict['best']}  ({verdict['gain']:+.1f} P1 fps vs default, "
                  f"{verdict['pct']:+.1f}%)")
            if kind == "clear":
                print("verdict: CLEAR WIN - worst run of the winner beats the best run of default.")
            else:
                print("verdict: within noise - run ranges overlap with default. "
                      "Add more runs before trusting it; otherwise leave default.")
        report_gpu_telemetry(configs)
        if min(x["runs"] for x in summary.values()) < 3:
            print("note: fewer than 3 runs per config - indicative only, do not act on this verdict.")
    return 0


# --------------------------------------------------------------------------
# Windows plumbing (imported lazily so the stats/report code runs anywhere)
# --------------------------------------------------------------------------
def require_admin():
    import ctypes
    if not ctypes.windll.shell32.IsUserAnAdmin():
        sys.exit("error: run this from an administrator prompt")


def policy_key_path(instance_id):
    return (f"SYSTEM\\ControlSet001\\Enum\\{instance_id}"
            "\\Device Parameters\\Interrupt Management\\Affinity Policy")


def read_policy(instance_id):
    """Return the existing (DevicePolicy, AssignmentSetOverride) or None."""
    import winreg
    try:
        with winreg.OpenKey(winreg.HKEY_LOCAL_MACHINE, policy_key_path(instance_id), 0,
                            winreg.KEY_READ | winreg.KEY_WOW64_64KEY) as key:
            out = {}
            for name in ("DevicePolicy", "AssignmentSetOverride"):
                try:
                    out[name] = winreg.QueryValueEx(key, name)  # (value, type)
                except FileNotFoundError:
                    out[name] = None
            return out
    except FileNotFoundError:
        return None


def set_policy(instance_id, cpu):
    import winreg
    mask = (1 << cpu).to_bytes(8, "little").rstrip(b"\x00")
    with winreg.CreateKeyEx(winreg.HKEY_LOCAL_MACHINE, policy_key_path(instance_id), 0,
                            winreg.KEY_SET_VALUE | winreg.KEY_WOW64_64KEY) as key:
        winreg.SetValueEx(key, "DevicePolicy", 0, winreg.REG_DWORD, 4)  # SpecifiedProcessors
        winreg.SetValueEx(key, "AssignmentSetOverride", 0, winreg.REG_BINARY, mask)


def clear_policy(instance_id):
    import winreg
    try:
        with winreg.OpenKey(winreg.HKEY_LOCAL_MACHINE, policy_key_path(instance_id), 0,
                            winreg.KEY_SET_VALUE | winreg.KEY_WOW64_64KEY) as key:
            for name in ("DevicePolicy", "AssignmentSetOverride"):
                try:
                    winreg.DeleteValue(key, name)
                except FileNotFoundError:
                    pass
    except FileNotFoundError:
        pass


def restore_policy(instance_id, original):
    """Put the registry back exactly how it was before the sweep."""
    import winreg
    clear_policy(instance_id)
    if not original:
        return
    with winreg.CreateKeyEx(winreg.HKEY_LOCAL_MACHINE, policy_key_path(instance_id), 0,
                            winreg.KEY_SET_VALUE | winreg.KEY_WOW64_64KEY) as key:
        for name, val in original.items():
            if val is not None:
                winreg.SetValueEx(key, name, 0, val[1], val[0])


def restart_device(instance_id, settle, strict=False):
    r = subprocess.run(["pnputil", "/restart-device", instance_id],
                       capture_output=True, text=True)
    ok = r.returncode == 0
    if not ok:
        msg = (r.stdout + r.stderr).strip()
        if strict:
            raise RuntimeError(f"pnputil /restart-device failed ({r.returncode}): {msg}")
        print(f"  warning: pnputil returned {r.returncode}: {msg}")
        print("  the policy is written but may not be active until a reboot.")
    sleep_abortable(settle)
    return ok


def apply_config(instance_id, config, restart, settle, strict=False):
    if config.startswith("default"):  # 'default' and the 'default2' drift check
        clear_policy(instance_id)
    else:
        set_policy(instance_id, int(config.removeprefix("cpu")))
    if restart == "pnputil":
        restart_device(instance_id, settle, strict)


def cmd_list(_args):
    ps = ("Get-PnpDevice -PresentOnly -Class Net,USB,SCSIAdapter,Display,HDC,MEDIA,System "
          "| Where-Object { $_.InstanceId -like 'PCI\\*' } "
          "| Select-Object Class,FriendlyName,InstanceId | ConvertTo-Json")
    r = subprocess.run(["powershell", "-NoProfile", "-Command", ps],
                       capture_output=True, text=True)
    if r.returncode != 0 or not r.stdout.strip():
        sys.exit(f"could not enumerate devices: {r.stderr.strip()}")
    devs = json.loads(r.stdout)
    if isinstance(devs, dict):
        devs = [devs]
    wanted = [d for d in devs if d["Class"] in ("Net", "USB", "SCSIAdapter", "Display", "HDC", "MEDIA")]
    for d in sorted(wanted, key=lambda d: d["Class"]):
        print(f"{d['Class']:<12}{d['FriendlyName']}\n{'':<12}{d['InstanceId']}\n")
    print("Pass the InstanceId (quoted) to --device. Restart behaviour:")
    print("  Net / USB controller : --restart pnputil works (USB briefly drops your mouse/keyboard)")
    print("  GPU / NVMe / SATA    : use --restart none and reboot between configs (see bench)")
    return 0


# --------------------------------------------------------------------------
# Game driving (same keystroke approach as cs2_automated_benchmarks)
# --------------------------------------------------------------------------
def sleep_abortable(seconds):
    if abort.wait(seconds):
        raise KeyboardInterrupt("aborted with F8")


def start_abort_listener():
    from pynput.keyboard import Key, Listener

    def on_press(key):
        if key == Key.f8:
            print("\n[F8] abort requested")
            abort.set()
            stopped.set()
            return False

    Listener(on_press=on_press, daemon=True).start()


def find_game_window(title="Counter-Strike 2"):
    import ctypes
    return ctypes.windll.user32.FindWindowW(None, title)


def focus_game(title="Counter-Strike 2"):
    import ctypes
    u = ctypes.windll.user32
    hwnd = find_game_window(title)
    if not hwnd:
        sys.exit(f"error: window '{title}' not found - start CS2 and sit at the main menu")
    u.ShowWindow(hwnd, 9)  # SW_RESTORE
    u.keybd_event(0x12, 0, 0, 0)  # tap Alt: lets SetForegroundWindow succeed from a background process
    u.keybd_event(0x12, 0, 2, 0)
    u.SetForegroundWindow(hwnd)
    time.sleep(1.0)


def game_running(args):
    r = subprocess.run(["tasklist", "/FI", f"IMAGENAME eq {args.game_process}", "/NH"],
                       capture_output=True, text=True)
    return args.game_process.lower() in r.stdout.lower()


def kill_game(args):
    subprocess.run(["taskkill", "/F", "/IM", args.game_process], capture_output=True)
    for _ in range(30):
        if not game_running(args):
            break
        sleep_abortable(1)
    sleep_abortable(5)


def launch_game(args, on_spawn=None):
    """Start CS2 through Steam and wait until its window exists and the menu has settled.

    on_spawn(pid) is called as soon as the process exists (so affinity/priority are in
    place before the game builds its thread pools) and once more after the menu settles.
    """
    url = (f"steam://run/730//{args.launch_args.replace(' ', '%20')}/" if args.launch_args
           else "steam://rungameid/730")
    print("  launching CS2...")
    os.startfile(url)  # Windows only
    deadline = time.time() + args.boot_timeout
    # Steam can keep the previous launch stuck in "WaitingGameWindow" and ignore the next
    # URL; a repeat request completes the stuck one and the one after that launches.
    resend_at = [time.time() + 30, time.time() + 60]
    spawned = False
    while True:
        if not spawned and resend_at and time.time() > resend_at[0]:
            resend_at.pop(0)
            print("  CS2 not up yet, re-sending the Steam launch request")
            os.startfile(url)
        pid = find_pid(args)
        if pid and not spawned:
            spawned = True
            if on_spawn:
                on_spawn(pid)
        if spawned and find_game_window():
            break
        if time.time() > deadline:
            raise RuntimeError(f"CS2 did not start within {args.boot_timeout}s "
                               "(is Steam running and logged in?)")
        sleep_abortable(0.5)
    sleep_abortable(args.boot_wait)  # main menu settle
    if on_spawn:
        pid = find_pid(args)
        if pid:
            on_spawn(pid)


def type_line(kb, text):
    for ch in text:
        kb.press(ch)
        kb.release(ch)
        time.sleep(0.01)


def tap(kb, key, wait=0.0):
    kb.press(key)
    kb.release(key)
    if wait:
        sleep_abortable(wait)


def send_console_command(kb, command, state, leave_open=False):
    """Run a console command regardless of whether the console is already open.

    The ` key only TOGGLES the console, so blindly pressing it breaks when the
    benchmark map leaves the console open (the command then gets typed into the
    game and the console re-opens). Modes:
      esc    (default) Esc first - closes an open console (or opens the pause menu,
             which the map change dismisses) - then ` always opens the console.
      closed assume the console is closed at the start (old behaviour)
      open   assume the console is already open at the start
    """
    from pynput.keyboard import Key
    if state == "esc":
        tap(kb, Key.esc, 0.8)
        tap(kb, "`", 1.0)
    elif state == "closed":
        tap(kb, "`", 1.0)
    # state == "open": nothing to press, console is already open
    type_line(kb, command)
    sleep_abortable(1.0)
    tap(kb, Key.enter, 1.0)
    if not leave_open:
        tap(kb, "`")


class GpuSampler:
    """Polls nvidia-smi once a second in a background thread (clock, memory clock, power, temp).

    Only samples taken while the GPU is actually busy (util >= min_util) are kept, so
    menus and map loading do not drag the medians down.
    """
    QUERY = "clocks.gr,clocks.mem,power.draw,temperature.gpu,utilization.gpu"

    def __init__(self, index=0, min_util=30):
        self.index, self.min_util = index, min_util
        self.samples = []
        self._stop = threading.Event()
        self._t = threading.Thread(target=self._loop, daemon=True)

    def _loop(self):
        while not self._stop.is_set():
            try:
                r = subprocess.run(
                    ["nvidia-smi", "-i", str(self.index), f"--query-gpu={self.QUERY}",
                     "--format=csv,noheader,nounits"],
                    capture_output=True, text=True, timeout=5)
                vals = [float(x) for x in r.stdout.strip().split(",")]
                if len(vals) == 5 and vals[4] >= self.min_util:
                    self.samples.append(vals)
            except Exception:
                pass
            self._stop.wait(1.0)

    def start(self):
        self._t.start()

    def stop(self):
        self._stop.set()
        self._t.join(timeout=8)
        if not self.samples:
            return {}
        col = lambda i: [s[i] for s in self.samples]
        return {
            "gpu_clock_mhz": round(statistics.median(col(0))),
            "gpu_clock_min_mhz": round(percentile_list(col(0), 5)),
            "gpu_mem_mhz": round(statistics.median(col(1))),
            "gpu_power_w": round(statistics.median(col(2)), 1),
            "gpu_temp_c": round(max(col(3))),
            "gpu_samples": len(self.samples),
        }


def run_one_benchmark(args, group, config, run_idx, capture=True):
    from pynput.keyboard import Controller
    kb = Controller()

    if getattr(args, "relaunch", False) and not game_running(args):
        print("  CS2 is not running - relaunching")
        launch_game(args)
    focus_game()
    send_console_command(kb, args.command, args.console_state)
    sleep_abortable(args.load_wait)  # map load
    post = getattr(args, "post_load_command", None)
    if post:  # e.g. fps_max: the benchmark map ignores/resets it when set before the load
        send_console_command(kb, post, "closed")  # console is known to be closed again here
        sleep_abortable(1.0)
    rb = getattr(args, "rebind_cap", None)
    if rb:  # the map runs 'fps_max 0' ~7 s after round start; re-apply the cap with silent key taps
        import threading
        from pynput.keyboard import Key

        def _spam():
            for _ in range(20):
                if abort.is_set():
                    return
                kb.press(Key.f9)
                kb.release(Key.f9)
                time.sleep(1.0)
        threading.Thread(target=_spam, daemon=True).start()

    if not capture:
        sleep_abortable(args.window + args.tail)
        return None

    os.makedirs(RAW_DIR, exist_ok=True)
    stamp = time.strftime("%Y%m%d-%H%M%S")
    csv_path = os.path.join(RAW_DIR, f"{group}_{config}_run{run_idx}_{stamp}.csv")
    sampler = GpuSampler(getattr(args, "gpu_index", 0)) if getattr(args, "telemetry", False) else None
    if sampler:
        sampler.start()
    try:
        subprocess.run(
            [args.presentmon, "-stop_existing_session", "-no_top",
             "-timed", str(args.window), "-process_name", args.game_process,
             "-output_file", csv_path, "-terminate_after_timed"],
            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
    finally:
        tele = sampler.stop() if sampler else {}
    if abort.is_set():
        raise KeyboardInterrupt("aborted with F8")
    if not os.path.exists(csv_path):
        raise InvalidRun("PresentMon produced no CSV (did CS2 crash or close?)")
    sleep_abortable(args.tail)

    m = analyze_presentmon_csv(csv_path, gate=args.gate, duration=args.duration)
    exp_cap = getattr(args, "expect_cap", None)
    if exp_cap:
        med_fps = 1000 / m["ft_median_ms"]
        if med_fps > exp_cap * 1.10:
            raise InvalidRun(f"the {exp_cap} fps cap is not in effect (median {med_fps:.0f} fps) - "
                             "limiter or fps_max did not apply")
    row = {"group": group, "config": config, "run": run_idx,
           "timestamp": stamp, "csv": os.path.basename(csv_path), **m, **tele}
    append_run(row)
    gpu_txt = (f" | GPU {tele['gpu_clock_mhz']} MHz, mem {tele['gpu_mem_mhz']}, "
               f"{tele['gpu_power_w']} W, max {tele['gpu_temp_c']}C") if tele else ""
    print(f"  {group}/{config} run {run_idx}: gameplay began at {m['bench_start_s']:.0f}s | "
          f"avg {m['avg_fps']:.0f}  P1 {m['p1_fps']:.0f}  "
          f"1%low {m['low1_fps']:.0f}  1s-max P95 {m['max1s_p95_ms']:.2f} ms{gpu_txt}")
    return row


def run_valid(args, group, config, run_idx):
    """Captured run with automatic retry when the map never reached gameplay."""
    for attempt in range(args.retries + 1):
        try:
            return run_one_benchmark(args, group, config, run_idx)
        except InvalidRun as e:
            more = attempt < args.retries
            print(f"  run invalid: {e}\n  {'retrying...' if more else 'giving up on this run.'}")
            sleep_abortable(5)
    return None


def check_presentmon(args):
    if not os.path.exists(args.presentmon):
        sys.exit(f"PresentMon not found at {args.presentmon}\n"
                 "pass --presentmon <path to PresentMon-1.10.0-x64.exe>")


def countdown(n=5, unattended=False):
    if unattended:
        print(f"Fully unattended: the script closes and launches CS2 itself. Starting in {n}s.\n"
              "You can walk away. Don't use the keyboard or mouse while it runs (F8 aborts).")
    else:
        print(f"Switch to CS2 main menu and do not touch keyboard/mouse. Starting in {n}s "
              "(F8 aborts).")
    sleep_abortable(n)


def keep_awake():
    """Stop Windows sleeping or locking the screen during a long unattended run."""
    try:
        import ctypes
        # ES_CONTINUOUS | ES_SYSTEM_REQUIRED | ES_DISPLAY_REQUIRED
        ctypes.windll.kernel32.SetThreadExecutionState(0x80000000 | 0x1 | 0x2)
    except Exception:
        pass


def find_gpu():
    ps = ("Get-PnpDevice -PresentOnly -Class Display "
          "| Where-Object { $_.InstanceId -like 'PCI\\*' } "
          "| Select-Object FriendlyName,InstanceId | ConvertTo-Json")
    r = subprocess.run(["powershell", "-NoProfile", "-Command", ps], capture_output=True, text=True)
    if r.returncode != 0 or not r.stdout.strip():
        sys.exit("could not find a GPU - pass --device with the InstanceId from 'list'")
    devs = json.loads(r.stdout)
    if isinstance(devs, dict):
        devs = [devs]
    if len(devs) != 1:
        names = "\n".join(f"  {d['FriendlyName']}: {d['InstanceId']}" for d in devs)
        sys.exit(f"found {len(devs)} display devices, pass --device explicitly:\n{names}")
    print(f"GPU: {devs[0]['FriendlyName']}")
    return devs[0]["InstanceId"]


# --------------------------------------------------------------------------
# Commands
# --------------------------------------------------------------------------
def parse_cpus(spec):
    cpus = []
    for part in spec.split(","):
        if "-" in part:
            a, b = part.split("-")
            cpus.extend(range(int(a), int(b) + 1))
        else:
            cpus.append(int(part))
    return sorted(set(cpus))


def sweep_interleaved(args, configs):
    """Game stays open; configs are rotated round-robin (NIC / USB style devices)."""
    for i in range(args.warmups):
        print(f"warmup {i + 1}/{args.warmups}")
        run_one_benchmark(args, args.tag, "default", 0, capture=False)
    for rnd in range(args.runs):
        order = configs[rnd % len(configs):] + configs[:rnd % len(configs)]
        print(f"\nround {rnd + 1}/{args.runs}: {', '.join(order)}")
        for config in order:
            apply_config(args.device, config, args.restart, args.settle)
            run_valid(args, args.tag, config, rnd + 1)


def sweep_relaunch(args, configs):
    """Fully unattended: for every config close CS2, change policy, restart the device,
    relaunch CS2, warm up, measure. A final 'default2' pass measures drift."""
    for i, config in enumerate(configs):
        print(f"\n=== config {i + 1}/{len(configs)}: {config} ===")
        try:
            kill_game(args)
            apply_config(args.device, config, "pnputil", args.settle, strict=True)
            launch_game(args)
            warm = args.warmups if i == 0 else args.relaunch_warmups
            for w in range(warm):
                print(f"  warmup {w + 1}/{warm}")
                run_one_benchmark(args, args.tag, config, 0, capture=False)
            for r in range(args.runs):
                run_valid(args, args.tag, config, r + 1)
        except KeyboardInterrupt:
            raise
        except Exception as e:  # keep going: one bad config must not waste the whole night
            print(f"  config {config} failed: {e}")


def cmd_sweep(args):
    session_start = time.strftime("%Y%m%d-%H%M%S")
    require_admin()
    check_presentmon(args)
    cpus = parse_cpus(args.cpus)
    configs = ["default"] + [f"cpu{c}" for c in cpus]
    per_run = args.load_wait + args.window + args.tail + 5 + 3
    if args.relaunch:
        configs.append("default2")  # drift check
        per_cfg = (args.settle + 15 + args.boot_wait + 30
                   + (args.relaunch_warmups + args.runs) * per_run)
        total = len(configs) * per_cfg + (args.warmups - args.relaunch_warmups) * per_run
    else:
        total = (len(configs) * args.runs + args.warmups) * per_run
    print(f"device : {args.device}\ngroup  : {args.tag}\nconfigs: {', '.join(configs)}\n"
          f"runs   : {args.runs} each, "
          f"{'game relaunched per config' if args.relaunch else 'round-robin order'}\n"
          f"estimate: ~{total / 60:.0f} minutes\n")

    original = read_policy(args.device)
    keep_awake()
    start_abort_listener()
    countdown(10 if args.relaunch else 5, unattended=args.relaunch)
    try:
        if args.relaunch:
            sweep_relaunch(args, configs)
        else:
            sweep_interleaved(args, configs)
    except KeyboardInterrupt as e:
        print(f"\nstopped: {e}")
    finally:
        abort.clear()  # F8 must not cancel the restore/cleanup below
        try:
            if args.relaunch:
                kill_game(args)  # never restart a GPU underneath a running game
            restore_policy(args.device, original)
            if args.restart == "pnputil":
                restart_device(args.device, args.settle)
            print("\npolicy restored to its original state.")
        except Exception as e:
            print(f"\nWARNING: could not fully restore the policy automatically: {e}\n"
                  "Check the device in GoInterruptPolicy.")
    print()
    rc = cmd_report(argparse.Namespace(group=args.tag, since=session_start))

    if args.apply_winner:
        runs = load_runs(args.tag, session_start).get(args.tag, {})
        if runs:
            _, _, _, verdict = summarize(runs)
            if verdict["kind"] == "clear":
                apply_config(args.device, verdict["best"], args.restart, args.settle)
                print(f"\napplied winning config: {verdict['best']}")
            else:
                print("\nno clear winner - original policy left in place.")
    return rc


def cmd_gpu(args):
    """Unattended GPU sweep with sensible defaults."""
    args.device = args.device or find_gpu()
    args.tag = "gpu"
    args.restart = "pnputil"
    args.relaunch = True
    return cmd_sweep(args)


# --------------------------------------------------------------------------
# Process affinity / priority sweep (no device restart, no game relaunch needed)
# --------------------------------------------------------------------------
PRIORITY = {"idle": 0x40, "below": 0x4000, "normal": 0x20, "above": 0x8000, "high": 0x80}


def parse_proc_config(text, ncpu):
    """'all' | '1-7' | '2-7@high' -> {name, mask, priority}. 'all' (normal prio) is the baseline."""
    spec, _, prio = text.strip().partition("@")
    prio = prio or "normal"
    if prio not in PRIORITY:
        raise ValueError(f"unknown priority '{prio}' (use {', '.join(PRIORITY)})")
    cpus = list(range(ncpu)) if spec in ("all", "default") else parse_cpus(spec)
    if any(c >= ncpu or c < 0 for c in cpus):
        raise ValueError(f"'{text}' uses a CPU outside 0-{ncpu - 1}")
    name = "default" if (spec in ("all", "default") and prio == "normal") else text.strip()
    return {"name": name, "mask": sum(1 << c for c in cpus), "priority": PRIORITY[prio]}


def find_pid(args):
    import io
    r = subprocess.run(["tasklist", "/FI", f"IMAGENAME eq {args.game_process}", "/FO", "CSV", "/NH"],
                       capture_output=True, text=True)
    for row in csv.reader(io.StringIO(r.stdout)):
        if row and row[0].lower() == args.game_process.lower():
            return int(row[1])
    return None


def process_policy(pid, mask=None, priority=None):
    """Get (or set) a process's affinity mask and priority class. Returns (mask, priority, sys_mask)."""
    import ctypes
    from ctypes import wintypes
    k = ctypes.windll.kernel32
    k.OpenProcess.restype = ctypes.c_void_p
    k.OpenProcess.argtypes = [wintypes.DWORD, wintypes.BOOL, wintypes.DWORD]
    k.GetProcessAffinityMask.argtypes = [ctypes.c_void_p, ctypes.POINTER(ctypes.c_size_t),
                                         ctypes.POINTER(ctypes.c_size_t)]
    k.SetProcessAffinityMask.argtypes = [ctypes.c_void_p, ctypes.c_size_t]
    k.GetPriorityClass.argtypes = [ctypes.c_void_p]
    k.SetPriorityClass.argtypes = [ctypes.c_void_p, wintypes.DWORD]
    k.CloseHandle.argtypes = [ctypes.c_void_p]
    # PROCESS_SET_INFORMATION | PROCESS_QUERY_LIMITED_INFORMATION - the minimum needed
    h = k.OpenProcess(0x0200 | 0x1000, False, pid)
    if not h:
        raise RuntimeError(f"OpenProcess failed for pid {pid} (error {ctypes.GetLastError()})")
    try:
        cur, sysm = ctypes.c_size_t(), ctypes.c_size_t()
        if not k.GetProcessAffinityMask(h, ctypes.byref(cur), ctypes.byref(sysm)):
            raise RuntimeError("GetProcessAffinityMask failed")
        cur_prio = k.GetPriorityClass(h)
        if mask is not None and not k.SetProcessAffinityMask(h, mask):
            raise RuntimeError(f"SetProcessAffinityMask({mask:#x}) failed (error {ctypes.GetLastError()})")
        if priority is not None and not k.SetPriorityClass(h, priority):
            raise RuntimeError(f"SetPriorityClass failed (error {ctypes.GetLastError()})")
        return cur.value, cur_prio, sysm.value
    finally:
        abort.clear()  # F8 must not cancel the restore/cleanup below
        k.CloseHandle(h)


def ensure_game(args):
    if not game_running(args):
        print("  CS2 is not running - launching")
        launch_game(args)


def build_schedule(names, runs, mode):
    """[(round, config)]. 'config' = blocked (all runs of a config together, game relaunched per config);
    otherwise round-robin with the order rotated every round."""
    if mode == "config":
        return [(r, n) for n in names for r in range(runs)]
    out = []
    for rnd in range(runs):
        k = rnd % len(names)
        out += [(rnd, n) for n in names[k:] + names[:k]]
    return out


def run_schedule(args, names, apply_fn, verify_fn, prepare_fn=None):
    """Run every (round, config), optionally restarting CS2 so each config starts from a fresh game.

    --restart-game none   : same game session throughout (fast, but uptime drift)
    --restart-game config : relaunch CS2 once per config (blocked order)
    --restart-game run    : relaunch CS2 before EVERY run (slowest, most rigorous)
    apply_fn(name, pid) puts the config in place; verify_fn(name, fatal) checks it stuck.
    """
    mode = getattr(args, "restart_game", "none")
    if mode == "none":
        for i in range(args.warmups):
            print(f"warmup {i + 1}/{args.warmups}")
            ensure_game(args)
            apply_fn("default", find_pid(args))
            run_one_benchmark(args, args.tag, "default", 0, capture=False)

    prev = None
    shown = None
    for rnd, name in build_schedule(names, args.runs, mode):
        header = name if mode == "config" else rnd
        if header != shown:
            shown = header
            print(f"\n=== config {name} ===" if mode == "config" else
                  f"\nround {rnd + 1}/{args.runs}")
        try:
            if mode == "run" or (mode == "config" and name != prev):
                print(f"  restarting CS2 for '{name}'")
                kill_game(args)
                if prepare_fn:
                    prepare_fn(name)  # e.g. swap RTSS profile / pick fps_max while the game is closed
                launch_game(args, on_spawn=lambda gp, n=name: apply_fn(n, gp))
                for w in range(args.relaunch_warmups):
                    print(f"  warmup {w + 1}/{args.relaunch_warmups}")
                    run_one_benchmark(args, args.tag, name, 0, capture=False)
            else:
                ensure_game(args)
                apply_fn(name, find_pid(args))
            prev = name
            sleep_abortable(3)
            verify_fn(name, True)
            run_valid(args, args.tag, name, rnd + 1)
            verify_fn(name, False)
        except KeyboardInterrupt:
            raise
        except Exception as e:  # one bad run must not waste the whole sweep
            print(f"  config {name} failed: {e}")


def restart_cost_seconds(args, n_configs):
    """Extra wall-clock time caused by relaunching CS2."""
    per_run = args.load_wait + args.window + args.tail + 5 + 3
    mode = getattr(args, "restart_game", "none")
    launches = {"none": 0, "config": n_configs, "run": n_configs * args.runs}[mode]
    return launches * (10 + 15 + args.boot_wait + 30 + args.relaunch_warmups * per_run)


def verify_policy(args, mask, prio, name, fatal):
    """Detect another program (Process Lasso, ...) silently undoing the affinity/priority we set."""
    pid = find_pid(args)
    if pid is None:
        return
    cur_mask, cur_prio, _ = process_policy(pid)
    if cur_mask == mask and cur_prio == prio:
        return
    msg = (f"CS2 affinity/priority ({cur_mask:#x}, class {cur_prio:#x}) no longer matches config "
           f"'{name}' ({mask:#x}, class {prio:#x}). Another program (Process Lasso?) changed it back.")
    if fatal:
        raise RuntimeError(msg + " Run skipped - close that program and rerun.")
    print("  WARNING: " + msg + " This run's result is invalid.")


def cmd_proc(args):
    session_start = time.strftime("%Y%m%d-%H%M%S")
    require_admin()
    check_presentmon(args)
    args.relaunch = True  # if CS2 crashes mid-sweep, relaunch it
    keep_awake()
    start_abort_listener()

    ensure_game(args)
    pid = find_pid(args)
    if pid is None:
        sys.exit("could not find the CS2 process")
    orig_mask, orig_prio, sys_mask = process_policy(pid)
    ncpu = bin(sys_mask).count("1")
    configs = [parse_proc_config(c, ncpu) for c in args.configs.split(";") if c.strip()]
    if not any(c["name"] == "default" for c in configs):
        configs.insert(0, parse_proc_config("all", ncpu))  # baseline is mandatory
    names = [c["name"] for c in configs]
    by_name = {c["name"]: c for c in configs}
    per_run = args.load_wait + args.window + args.tail + 5 + 3
    mode = args.restart_game
    total = (len(configs) * args.runs + (args.warmups if mode == "none" else 0)) * per_run \
        + restart_cost_seconds(args, len(configs))
    print(f"process : {args.game_process} (pid {pid}), {ncpu} CPUs\n"
          f"configs : {', '.join(names)}\n"
          f"runs    : {args.runs} each, "
          f"{'round-robin' if mode != 'config' else 'blocked'} order, CS2 restart: {mode}\n"
          f"estimate: ~{total / 60:.0f} minutes\n")
    countdown(10, unattended=True)

    def apply_fn(name, game_pid):
        c = by_name[name]
        process_policy(game_pid, c["mask"], c["priority"])

    def verify_fn(name, fatal):
        c = by_name[name]
        verify_policy(args, c["mask"], c["priority"], name, fatal)

    try:
        run_schedule(args, names, apply_fn, verify_fn)
    except KeyboardInterrupt as e:
        print(f"\nstopped: {e}")
    finally:
        abort.clear()  # F8 must not cancel the restore/cleanup below
        try:
            if game_running(args):
                process_policy(find_pid(args), orig_mask, orig_prio)
                print("\nCS2 affinity and priority restored to their original values.")
        except Exception as e:
            print(f"\nwarning: could not restore CS2 affinity/priority: {e}")
    print()
    rc = cmd_report(argparse.Namespace(group=args.tag, since=session_start))

    runs = load_runs(args.tag, session_start).get(args.tag, {})
    if runs:
        _, _, _, verdict = summarize(runs)
        if verdict["kind"] == "clear" and verdict["best"] in by_name:
            c = by_name[verdict["best"]]
            prio_name = next(k for k, v in PRIORITY.items() if v == c["priority"])
            print(f"\nTo make '{verdict['best']}' permanent, add a Process Lasso rule for {args.game_process}:"
                  f"\n  affinity mask {c['mask']:#x}, priority {prio_name}.")
    return rc


# --------------------------------------------------------------------------
# Windows settings sweep: Game Mode on/off x CS2 affinity, HAGS recorded per pass
# --------------------------------------------------------------------------
GAMEBAR_KEY = r"Software\Microsoft\GameBar"
GFX_KEY = r"SYSTEM\CurrentControlSet\Control\GraphicsDrivers"


def reg_get(root, path, name):
    import winreg
    try:
        with winreg.OpenKey(root, path) as k:
            return winreg.QueryValueEx(k, name)[0]
    except OSError:
        return None


def reg_set_dword(root, path, name, value):
    import winreg
    with winreg.CreateKeyEx(root, path, 0, winreg.KEY_SET_VALUE) as k:
        if value is None:
            try:
                winreg.DeleteValue(k, name)
            except OSError:
                pass
        else:
            winreg.SetValueEx(k, name, 0, winreg.REG_DWORD, int(value))


def game_mode_get():
    import winreg
    return reg_get(winreg.HKEY_CURRENT_USER, GAMEBAR_KEY, "AutoGameModeEnabled")


def game_mode_set(value):
    import winreg
    reg_set_dword(winreg.HKEY_CURRENT_USER, GAMEBAR_KEY, "AutoGameModeEnabled", value)


def hags_state():
    import winreg
    v = reg_get(winreg.HKEY_LOCAL_MACHINE, GFX_KEY, "HwSchMode")
    return {2: "on", 1: "off"}.get(v, f"unset({v})")


def parse_winset_config(text, ncpu):
    """'gm1' | 'gm0' | 'gm1+1-7@high' -> {name, gamemode, mask, priority}."""
    t = text.strip()
    gm_part, _, aff = t.partition("+")
    if gm_part not in ("gm0", "gm1"):
        raise ValueError(f"'{t}': config must start with gm0 or gm1")
    pc = parse_proc_config(aff or "all", ncpu)
    return {"name": t, "gamemode": int(gm_part[2]), "mask": pc["mask"], "priority": pc["priority"]}


def cmd_winset(args):
    session_start = time.strftime("%Y%m%d-%H%M%S")
    require_admin()
    check_presentmon(args)
    args.relaunch = True
    hags = hags_state()
    if not args.tag:
        args.tag = f"winset-hags{hags}"
    ncpu = os.cpu_count()
    configs = [parse_winset_config(c, ncpu) for c in args.configs.split(";") if c.strip()]
    names = [c["name"] for c in configs]
    by_name = {c["name"]: c for c in configs}
    orig_gm = game_mode_get()
    per_run = args.load_wait + args.window + args.tail + 5 + 3
    total = len(configs) * args.runs * per_run + restart_cost_seconds(args, len(configs))
    print(f"HAGS    : {hags} (reboot-only; this pass is tagged '{args.tag}')\n"
          f"GameMode: currently AutoGameModeEnabled={orig_gm}\n"
          f"configs : {', '.join(names)}\n"
          f"runs    : {args.runs} each, CS2 restart: {args.restart_game}\n"
          f"estimate: ~{total / 60:.0f} minutes\n")
    keep_awake()
    start_abort_listener()
    countdown(10, unattended=True)

    def prepare_fn(name):  # game is closed here: Game Mode is picked up when the game starts
        game_mode_set(by_name[name]["gamemode"])
        sleep_abortable(2)

    def apply_fn(name, game_pid):
        c = by_name[name]
        if game_pid:
            process_policy(game_pid, c["mask"], c["priority"])

    def verify_fn(name, fatal):
        c = by_name[name]
        gm = game_mode_get()
        if gm != c["gamemode"]:
            msg = f"Game Mode registry is {gm}, config '{name}' expects {c['gamemode']}"
            if fatal:
                raise RuntimeError(msg)
            print("  WARNING: " + msg)
        verify_policy(args, c["mask"], c["priority"], name, fatal)

    try:
        run_schedule(args, names, apply_fn, verify_fn, prepare_fn)
    except KeyboardInterrupt as e:
        print(f"\nstopped: {e}")
    finally:
        abort.clear()
        try:
            game_mode_set(orig_gm)
            print(f"\nGame Mode restored to AutoGameModeEnabled={orig_gm}.")
        except Exception as e:
            print(f"\nwarning: could not restore Game Mode: {e}")
    print()
    return cmd_report(argparse.Namespace(group=args.tag, since=session_start))


# --------------------------------------------------------------------------
# Background-process isolation: move everything except the game off the game's cores
# --------------------------------------------------------------------------
def list_processes():
    import io
    r = subprocess.run(["tasklist", "/FO", "CSV", "/NH"], capture_output=True, text=True)
    out = []
    for row in csv.reader(io.StringIO(r.stdout)):
        if len(row) > 1 and row[1].isdigit():
            out.append((row[0], int(row[1])))
    return out


def parse_iso_config(text, ncpu):
    """'all' | '0:1-7' | '0-1:2-7@high' | '0-1:all' -> background CPUs : game CPUs [@game priority]."""
    full = (1 << ncpu) - 1
    spec, _, prio = text.strip().partition("@")
    prio = prio or "normal"
    if prio not in PRIORITY:
        raise ValueError(f"unknown priority '{prio}'")
    if spec in ("all", "default"):
        return {"name": "default" if prio == "normal" else f"all@{prio}",
                "bg_mask": None, "game_mask": full, "priority": PRIORITY[prio]}
    bg_s, _, game_s = spec.partition(":")
    game_s = game_s or "all"
    def mask_of(sp):
        cpus = list(range(ncpu)) if sp == "all" else parse_cpus(sp)
        if any(c < 0 or c >= ncpu for c in cpus):
            raise ValueError(f"'{text}' uses a CPU outside 0-{ncpu - 1}")
        return sum(1 << c for c in cpus)
    name = f"bg{bg_s}_g{game_s}" + ("" if prio == "normal" else f"@{prio}")
    return {"name": name, "bg_mask": mask_of(bg_s), "game_mask": mask_of(game_s),
            "priority": PRIORITY[prio]}


def apply_background(state, bg_mask, skip, game_pid):
    """Set every other process to bg_mask (None = put everything back to its original mask).

    state remembers each process's ORIGINAL mask the first time we touch it.
    Protected processes (System, csrss, ...) refuse the call and are skipped.
    """
    moved = skipped = 0
    for name, pid in list_processes():
        if pid in (0, 4, game_pid) or name.lower() in skip:
            continue
        try:
            if bg_mask is None:
                if pid in state:
                    process_policy(pid, mask=state[pid])
                    moved += 1
            else:
                cur, _, sysm = process_policy(pid, mask=bg_mask)
                state.setdefault(pid, cur)
                moved += 1
        except Exception:
            skipped += 1
    return moved, skipped


def restore_background(state):
    ok = 0
    for pid, orig in list(state.items()):
        try:
            process_policy(pid, mask=orig)
            ok += 1
        except Exception:
            pass  # process already exited
    state.clear()
    return ok


def cmd_isolate(args):
    session_start = time.strftime("%Y%m%d-%H%M%S")
    require_admin()
    check_presentmon(args)
    args.relaunch = True
    keep_awake()
    start_abort_listener()

    ensure_game(args)
    game_pid = find_pid(args)
    if game_pid is None:
        sys.exit("could not find the CS2 process")
    g_orig_mask, g_orig_prio, sys_mask = process_policy(game_pid)
    ncpu = bin(sys_mask).count("1")
    configs = [parse_iso_config(c, ncpu) for c in args.configs.split(";") if c.strip()]
    if not any(c["name"] == "default" for c in configs):
        configs.insert(0, parse_iso_config("all", ncpu))
    names = [c["name"] for c in configs]
    by_name = {c["name"]: c for c in configs}
    skip = {x.strip().lower() for x in args.keep.split(";") if x.strip()}
    per_run = args.load_wait + args.window + args.tail + 5 + 3
    mode = args.restart_game
    total = (len(configs) * args.runs + (args.warmups if mode == "none" else 0)) * per_run \
        + restart_cost_seconds(args, len(configs))
    print(f"game    : {args.game_process} (pid {game_pid}), {ncpu} CPUs\n"
          f"configs : {', '.join(names)}   (bgX_gY = other processes on X, game on Y)\n"
          f"left alone: {', '.join(sorted(skip)) or 'nothing'} (+ protected system processes)\n"
          f"runs    : {args.runs} each, "
          f"{'round-robin' if mode != 'config' else 'blocked'} order, CS2 restart: {mode}\n"
          f"estimate: ~{total / 60:.0f} minutes\n"
          "Tip: leave your usual background apps (browser, Discord, ...) open, "
          "that is the load this test moves.\n")
    countdown(10, unattended=True)

    state = {}

    def apply_fn(name, gp):
        c = by_name[name]
        moved, skipped = apply_background(state, c["bg_mask"], skip, gp)
        process_policy(gp, c["game_mask"], c["priority"])
        if c["bg_mask"] is not None:
            print(f"  {name}: moved {moved} processes ({skipped} protected/denied)")

    def verify_fn(name, fatal):
        c = by_name[name]
        verify_policy(args, c["game_mask"], c["priority"], name, fatal)

    try:
        run_schedule(args, names, apply_fn, verify_fn)
    except KeyboardInterrupt as e:
        print(f"\nstopped: {e}")
    finally:
        abort.clear()  # F8 must not cancel the restore/cleanup below
        n = restore_background(state)
        print(f"\nrestored the original affinity of {n} processes.")
        try:
            if game_running(args):
                process_policy(find_pid(args), g_orig_mask, g_orig_prio)
        except Exception:
            pass
    print()
    return cmd_report(argparse.Namespace(group=args.tag, since=session_start))


def cmd_unpin(_args):
    """Emergency reset if a run was killed mid-way: every accessible process gets all CPUs."""
    require_admin()
    _, _, sys_mask = process_policy(os.getpid())
    ok = 0
    for name, pid in list_processes():
        if pid in (0, 4):
            continue
        try:
            process_policy(pid, mask=sys_mask)
            ok += 1
        except Exception:
            pass
    print(f"reset {ok} processes to all CPUs")
    return 0


# --------------------------------------------------------------------------
# Frame-limiter comparison: RTSS modes (async / front / back / reflex) vs in-game fps_max
# --------------------------------------------------------------------------
DEFAULT_RTSS_DIR = r"C:\Program Files (x86)\RivaTuner Statistics Server"
# config name -> (RTSS snapshot to load, or None = RTSS fully closed; whether the in-game fps_max cap is applied)
LIMITER_CONFIGS = {
    "uncapped": (None, False),    # RTSS closed: true baseline, no hooks in the present path
    "ingame": (None, True),       # RTSS closed: how you would really use the in-game limiter
    "rtss0": ("off", False),      # optional: RTSS running with limit 0 -> shows RTSS hook overhead alone
    "async": ("async", False),
    "front": ("front", False),
    "frontnp": ("frontnp", False),  # front edge sync with RTSS "passive waiting" switched OFF
    "back": ("back", False),
    "reflex": ("reflex", False),
}


def snap_key(base, cap):
    """None = RTSS closed; 'off' is cap-independent; capped modes are saved per cap, e.g. 'async-237'."""
    if base is None:
        return None
    return "off" if base == "off" else f"{base}-{cap}"


def snap_path(name):
    return os.path.join(RESULTS_DIR, "rtss_snapshots", name)


def tree_hash(path):
    h = hashlib.sha256()
    for root, _, files in sorted(os.walk(path)):
        for fn in sorted(files):
            fp = os.path.join(root, fn)
            h.update(os.path.relpath(fp, path).encode())
            with open(fp, "rb") as f:
                h.update(f.read())
    return h.hexdigest()


def changed_files(a, b):
    """Relative paths whose bytes differ between two folders."""
    out = []
    names = set()
    for base in (a, b):
        for root, _, files in os.walk(base):
            for fn in files:
                names.add(os.path.relpath(os.path.join(root, fn), base))
    for rel in sorted(names):
        fa, fb = os.path.join(a, rel), os.path.join(b, rel)
        if not (os.path.exists(fa) and os.path.exists(fb)):
            out.append(rel)
        else:
            with open(fa, "rb") as x, open(fb, "rb") as y:
                if x.read() != y.read():
                    out.append(rel)
    return out


def cmd_limiter_snapshot(args):
    """Save RTSS's current Profiles folder under a name (set the limiter in the RTSS UI first)."""
    src = os.path.join(args.rtss_dir, "Profiles")
    if not os.path.isdir(src):
        sys.exit(f"RTSS Profiles folder not found: {src}\npass --rtss-dir")
    if args.name != "off" and not args.cap:
        sys.exit("--cap is required for capped modes, e.g. --name async --cap 237 "
                 "(use the same number you typed into RTSS's framerate limit)")
    key = snap_key(args.name, args.cap)
    dst = snap_path(key)
    shutil.rmtree(dst, ignore_errors=True)
    shutil.copytree(src, dst)
    print(f"saved snapshot '{key}' ({tree_hash(dst)[:12]})")
    off = snap_path("off")
    if args.name != "off" and os.path.isdir(off):
        diff = changed_files(off, dst)
        print("files that differ from the 'off' snapshot: " + (", ".join(diff) or "NONE"))
        if not diff:
            print("warning: identical to 'off' - did you change the limiter in RTSS before this?")
    fr = snap_path(f"front-{args.cap}")
    if args.name == "frontnp" and os.path.isdir(fr):
        d2 = changed_files(fr, dst)
        print(f"files that differ from 'front-{args.cap}': " + (", ".join(d2) or "NONE"))
        if not d2:
            print("warning: identical to the 'front' snapshot - passive waiting was not changed")
    return 0


def rtss_exe(args):
    return os.path.join(args.rtss_dir, "RTSS.exe")


def rtss_running():
    r = subprocess.run(["tasklist", "/FI", "IMAGENAME eq RTSS.exe", "/NH"], capture_output=True, text=True)
    return "rtss.exe" in r.stdout.lower()


def stop_rtss():
    """Close RTSS completely, including its hook loader (which can still inject into new games).
    Returns True when RTSS is really gone."""
    for _ in range(2):
        for exe in ("RTSS.exe", "RTSSHooksLoader64.exe", "RTSSHooksLoader.exe"):
            subprocess.run(["taskkill", "/F", "/IM", exe], capture_output=True)
        sleep_abortable(3)
        if not rtss_running():
            return True
    print("  warning: RTSS.exe keeps coming back (MSI Afterburner restarting it?)")
    return False


def start_rtss(args):
    subprocess.Popen([rtss_exe(args)], cwd=args.rtss_dir)
    sleep_abortable(6)


def load_rtss_profiles(args, src):
    """Close RTSS, drop a saved Profiles folder in, start RTSS again (so it reads it fresh)."""
    stop_rtss()
    shutil.copytree(src, os.path.join(args.rtss_dir, "Profiles"), dirs_exist_ok=True)
    start_rtss(args)


def report_limiter(group, configs, cap=None):
    print(f"\n=== {group} ===")
    print(f"{'config':<10}{'runs':>5}{'avg':>8}{'med fps':>9}{'1%low':>8}{'0.1%low':>9}"
          f"{'ft sigma':>10}{'P99 ms':>8}{'P99.9 ms':>10}{'1s-max P95':>12}")
    base = None
    rows = {}
    for cfg, runs in configs.items():
        def med(k):
            vals = [float(r[k]) for r in runs if r.get(k) not in (None, "")]
            return statistics.median(vals) if vals else float("nan")
        med_ms = med("ft_median_ms")
        rows[cfg] = {
            "runs": len(runs), "avg": med("avg_fps"),
            "med_fps": 1000 / med_ms if med_ms == med_ms and med_ms > 0 else float("nan"),
            "low1": med("low1_fps"), "low01": med("low01_fps"),
            "sigma": med("ft_stdev_ms"), "p99": med("ft_p99_ms"), "p999": med("ft_p999_ms"),
            "p95": med("max1s_p95_ms"),
        }
    base = rows.get("uncapped")
    for cfg, r in rows.items():
        print(f"{cfg:<10}{r['runs']:>5}{r['avg']:>8.1f}{r['med_fps']:>9.1f}{r['low1']:>8.1f}{r['low01']:>9.1f}"
              f"{r['sigma']:>10.3f}{r['p99']:>8.2f}{r['p999']:>10.2f}{r['p95']:>12.2f}")
    print()
    if cap:
        for cfg, r in rows.items():
            capped = cfg != "uncapped"
            if capped and abs(r["med_fps"] - cap) / cap > 0.10:
                print(f"warning: '{cfg}' median fps {r['med_fps']:.0f} is not near the {cap} cap - "
                      "the limiter may not have been in effect for that config.")
            if not capped and r["med_fps"] < cap * 1.1:
                print(f"note: 'uncapped' median fps {r['med_fps']:.0f} is close to the cap; "
                      "a cap this high cannot show much difference.")
    if base:
        for cfg, r in rows.items():
            if cfg != "uncapped":
                print(f"{cfg:<8} vs uncapped: avg {100 * (r['avg'] / base['avg'] - 1):+.1f}%, "
                      f"frametime sigma {100 * (r['sigma'] / base['sigma'] - 1):+.0f}%, "
                      f"P99.9 {100 * (r['p999'] / base['p999'] - 1):+.0f}%")
    print("\nReading this table: a limiter's job is smoother pacing, not more fps, so judge it by "
          "'ft sigma' (frametime spread) and the P99 / P99.9 frametimes, lower is better. "
          "Input latency is NOT measured here - that is the other half of the front/back/async/reflex trade-off.")


def limiter_preflight(args, cap):
    """Everything that can be checked before hours of benchmarking. Returns the config names."""
    names = [c.strip() for c in args.configs.split(";") if c.strip()]
    bad = [n for n in names if n not in LIMITER_CONFIGS]
    if bad:
        sys.exit(f"unknown config(s): {', '.join(bad)} (choose from {', '.join(LIMITER_CONFIGS)})")
    if "uncapped" not in names and not getattr(args, "no_baseline", False):
        names.insert(0, "uncapped")
    need = sorted({snap_key(LIMITER_CONFIGS[n][0], cap) for n in names} - {None})
    missing = [n for n in need if not os.path.isdir(snap_path(n))]
    if missing:
        sys.exit("missing RTSS snapshots: " + ", ".join(missing) +
                 f"\nSet the limiter in RTSS (limit {cap}), then run e.g.: "
                 f"python affinity_sweep.py limiter-snapshot --name async --cap {cap}\n"
                 "(the 'off' snapshot needs no --cap)")
    hashes = {n: tree_hash(snap_path(n)) for n in need}
    for i, a in enumerate(need):
        for b in need[i + 1:]:
            if hashes[a] == hashes[b]:
                sys.exit(f"snapshots '{a}' and '{b}' are byte-identical - the limiter mode is not "
                         "captured in RTSS's Profiles folder (or the UI was not changed between "
                         "snapshots). Aborting rather than benchmarking the same thing twice.")
    return names


def limiter_one(args, names, first):
    """One full sweep at args.cap (results group limiter-<cap>)."""
    session_start = time.strftime("%Y%m%d-%H%M%S")
    base_cmd = args.command
    base_launch = args.launch_args
    # the gameplay detector needs seconds with >= gate frames; a cap below the gate would make every
    # capped run look like a menu. Menus idle at ~120 fps, so keep the gate between that and the cap.
    gate = max(140, min(args.gate, int(args.cap * 0.75)))
    if gate != args.gate:
        print(f"gameplay gate lowered to {gate} fps for cap {args.cap}")
        args.gate = gate
    if args.cap < 190:
        print("warning: caps under ~190 fps are too close to the menu's ~120 fps for reliable gameplay detection")
    backup = os.path.join(RESULTS_DIR, f"rtss_backup_{session_start}_cap{args.cap}")
    shutil.copytree(os.path.join(args.rtss_dir, "Profiles"), backup, dirs_exist_ok=True)
    per_run = args.load_wait + args.window + args.tail + 5 + 3
    launches = len(names) if args.restart_game == "config" else len(names) * args.runs
    total = len(names) * args.runs * per_run + launches * (10 + 15 + args.boot_wait + 30 + 10
                                                           + args.relaunch_warmups * per_run)
    print(f"configs : {', '.join(names)}\ncap     : {args.cap} fps (same for every limiter)\n"
          f"runs    : {args.runs} each, CS2 restart: {args.restart_game}\n"
          f"estimate: ~{total / 60:.0f} minutes\n"
          f"RTSS profiles backed up to {backup}\n")
    if first:
        print("Make sure NVIDIA Reflex is OFF in CS2's video settings and no other limiter is active.")
        countdown(10, unattended=True)

    def prepare_fn(name):
        base, ingame = LIMITER_CONFIGS[name]
        snap = snap_key(base, args.cap)
        if snap is None:
            if not stop_rtss():
                # never record an 'RTSS closed' result while RTSS is still hooking the game
                raise RuntimeError("could not close RTSS - close MSI Afterburner / RTSS and rerun this config")
        else:
            load_rtss_profiles(args, snap_path(snap))
        args.command = base_cmd
        method = getattr(args, "ingame_method", "launch")
        args.launch_args = (f"{base_launch} +fps_max {args.cap}".strip()
                            if ingame and method in ("launch", "both") else base_launch)
        args.post_load_command = (f"fps_max {args.cap if ingame else 0}"
                                  if (not ingame or method in ("console", "both")) else None)
        args.rebind_cap = None
        if ingame and method == "rebind":
            args.post_load_command = f'bind F9 "fps_max {args.cap}"'
            args.rebind_cap = args.cap
        # configs that must be capped get verified; a run whose median fps is above the cap is rejected
        args.expect_cap = args.cap if (ingame or base not in (None, "off")) else None
        print(f"  config '{name}': RTSS {'closed' if snap is None else 'profile ' + repr(snap)}, "
              f"fps_max {args.cap if ingame else 0} via "
              f"{('launch option' + (' + console' if method == 'both' else '')) if ingame and method != 'console' else 'console after map load'}")

    try:
        run_schedule(args, names, lambda n, pid: None, lambda n, fatal: None, prepare_fn)
    except KeyboardInterrupt as e:
        print(f"\nstopped: {e}")
    finally:
        abort.clear()  # F8 must not cancel the restore/cleanup below
        args.command = base_cmd
        args.launch_args = base_launch
        args.post_load_command = None
        args.rebind_cap = None
        args.expect_cap = None
        try:
            kill_game(args)
            load_rtss_profiles(args, backup)
            print("\nRTSS profiles restored.")
        except Exception as e:
            print(f"\nWARNING: could not restore RTSS profiles automatically: {e}\n"
                  f"Copy the files in {backup} back to {os.path.join(args.rtss_dir, 'Profiles')}.")
    print()
    return cmd_report(argparse.Namespace(group=args.tag, since=session_start, cap=args.cap))


def cmd_limiter(args):
    """Unattended limiter comparison. --cap takes one value or a list: --cap 237,400 runs
    both sweeps back to back (about 78 minutes each) with no input from you."""
    require_admin()
    check_presentmon(args)
    args.relaunch = True
    caps = [int(c) for c in str(args.cap).split(",") if c.strip()]
    if not caps:
        sys.exit("--cap needs at least one number")
    if not os.path.exists(rtss_exe(args)):
        sys.exit(f"RTSS.exe not found at {rtss_exe(args)} - pass --rtss-dir")
    # A sweep that died before restoring leaves RTSS on a snapshot's settings, and the next sweep
    # would then back up (and later "restore") that wrong state. Detect it: the profile equals a
    # capped snapshot AND differs from the oldest backup, which was taken before any sweep touched it.
    prof = os.path.join(args.rtss_dir, "Profiles")
    snaps_root = os.path.join(RESULTS_DIR, "rtss_snapshots")
    backups = sorted(d for d in os.listdir(RESULTS_DIR) if d.startswith("rtss_backup_")) \
        if os.path.isdir(RESULTS_DIR) else []
    if backups and os.path.isdir(prof) and os.path.isdir(snaps_root):
        cur = tree_hash(prof)
        oldest = os.path.join(RESULTS_DIR, backups[0])
        if cur != tree_hash(oldest):
            for d in sorted(os.listdir(snaps_root)):
                if d != "off" and tree_hash(os.path.join(snaps_root, d)) == cur:
                    sys.exit(f"RTSS's current profile equals snapshot '{d}' but differs from your oldest "
                             f"backup ({backups[0]}) - it looks like the leftover of an aborted sweep.\n"
                             f"Restore it first (RTSS closed):\n"
                             f'  xcopy /Y /E "results\\{backups[0]}\\*" "{prof}\\"')
    # fail fast: every snapshot for every cap must be in place before hours of benchmarking
    plans = []
    for cap in caps:
        sub = argparse.Namespace(**vars(args))
        sub.cap = cap
        sub.tag = args.tag if (args.tag and len(caps) == 1) else f"limiter-{cap}"
        plans.append((sub, limiter_preflight(sub, cap)))
    keep_awake()
    start_abort_listener()

    rc = 0
    for i, (sub, names) in enumerate(plans):
        if stopped.is_set():
            break
        print(f"\n######## cap {sub.cap} ({i + 1}/{len(plans)}) ########")
        rc |= limiter_one(sub, names, first=(i == 0))
    print("\nAll done. Reminder: the sweep set CS2's fps_max cvar; set your usual fps_max again "
          "in the console. Results: results/runs.csv  (python affinity_sweep.py report --group limiter-<cap>)")
    return rc


# --------------------------------------------------------------------------
# GPU overclock / undervolt A/B (no game relaunch needed: clocks change live)
# --------------------------------------------------------------------------
def parse_gpu_profiles(text):
    """'default=1;uv=2;uvmem=3;pl=cmd:nvidia-smi -pl 150' -> {name: spec}.

    A bare number is an MSI Afterburner profile slot (MSIAfterburner.exe -ProfileN).
    'cmd:...' runs any shell command instead. 'default' (your stock/reference state) is required
    and always runs first, because the verdict compares everything against it.
    """
    out = {}
    for part in text.split(";"):
        part = part.strip()
        if not part:
            continue
        name, sep, spec = part.partition("=")
        name, spec = name.strip(), spec.strip()
        if not sep or not name or not spec:
            sys.exit(f"bad profile '{part}': use name=slot (e.g. uv=2) or name=cmd:<command>")
        if not (spec.isdigit() or spec.startswith("cmd:")):
            sys.exit(f"bad profile '{part}': spec must be an Afterburner slot number 1-5 or cmd:<command>")
        out[name] = spec
    if "default" not in out:
        sys.exit("--profiles must contain 'default=<slot>' (your stock settings saved in an Afterburner "
                 "slot, or default=cmd:<command that resets it>). It is the baseline for the verdict.")
    return {"default": out["default"], **{k: v for k, v in out.items() if k != "default"}}


def apply_gpu_profile(args, spec):
    if spec.isdigit():
        if not os.path.exists(args.afterburner):
            sys.exit(f"MSI Afterburner not found at {args.afterburner} - pass --afterburner, "
                     "or use name=cmd:<command> profiles")
        r = subprocess.run([args.afterburner, f"-Profile{spec}"], capture_output=True, text=True)
    else:
        r = subprocess.run(spec[4:], shell=True, capture_output=True, text=True)
    if r.returncode != 0:
        print(f"  warning: profile command returned {r.returncode}: {(r.stdout + r.stderr).strip()}")
    sleep_abortable(args.gpu_settle)


def check_nvidia_smi():
    if not shutil.which("nvidia-smi"):
        sys.exit("nvidia-smi not found on PATH (it ships with the NVIDIA driver, normally in "
                 r"C:\Windows\System32)")


def cmd_gpuoc(args):
    """Compare overclock/undervolt profiles on the real game. Round-robin order, rotated every
    round, so GPU heat soak and game uptime drift hit every profile equally."""
    session_start = time.strftime("%Y%m%d-%H%M%S")
    require_admin()
    check_presentmon(args)
    check_nvidia_smi()
    profiles = parse_gpu_profiles(args.profiles)
    if args.final not in profiles:
        sys.exit(f"--final '{args.final}' is not one of: {', '.join(profiles)}")
    args.relaunch = True
    args.restart_game = "none"
    args.telemetry = True
    names = list(profiles)
    per_run = args.load_wait + args.window + args.tail + 5 + 3 + args.gpu_settle
    total = (len(names) * args.runs + args.warmups) * per_run
    print(f"profiles: " + ", ".join(f"{n} ({s})" for n, s in profiles.items()) + "\n"
          f"runs    : {args.runs} each, round-robin order (rotated every round)\n"
          f"estimate: ~{total / 60:.0f} minutes\n"
          "Tip: let the PC idle-cool first, close overlays that change clocks, and make sure no profile "
          "is set to apply on startup that you did not list.\n")
    keep_awake()
    start_abort_listener()
    countdown(10, unattended=True)

    def apply_fn(name, pid):
        apply_gpu_profile(args, profiles[name])

    try:
        run_schedule(args, names, apply_fn, lambda n, fatal: None)
    except KeyboardInterrupt as e:
        print(f"\nstopped: {e}")
    finally:
        abort.clear()  # F8 must not cancel the restore below
        try:
            apply_gpu_profile(args, profiles[args.final])
            print(f"\nGPU left on profile '{args.final}'.")
        except BaseException as e:
            print(f"\nWARNING: could not restore the GPU profile automatically: {e}")
    print()
    rc = cmd_report(argparse.Namespace(group=args.tag, since=session_start))

    if args.apply_winner:
        runs = load_runs(args.tag, session_start).get(args.tag, {})
        if runs:
            _, _, _, verdict = summarize(runs)
            if verdict["kind"] == "clear" and verdict["best"] in profiles:
                apply_gpu_profile(args, profiles[verdict["best"]])
                print(f"applied winning profile: {verdict['best']}")
            else:
                print("no clear winner - left on the --final profile.")
    return rc


def count_driver_errors(seconds):
    """nvlddmkm (NVIDIA driver) events in the System log in the last N seconds: TDR / driver resets."""
    ps = ("(Get-WinEvent -FilterHashtable @{LogName='System';ProviderName='nvlddmkm';"
          f"StartTime=(Get-Date).AddSeconds(-{int(seconds)})}} -ErrorAction SilentlyContinue "
          "| Measure-Object).Count")
    r = subprocess.run(["powershell", "-NoProfile", "-Command", ps], capture_output=True, text=True)
    try:
        return int(r.stdout.strip() or 0)
    except ValueError:
        return 0


def cmd_gpuoc_stress(args):
    """FurMark pass per profile. Flags: FurMark exit code != 0, timeout/crash, NVIDIA driver errors
    in the event log, clock collapse. A pass here is necessary, not sufficient - a game session
    (or the CS2 benchmark itself) is the final stability test, because FurMark is a power-virus
    load that sits at the power limit and does not stress an undervolt the same way."""
    require_admin()
    check_nvidia_smi()
    if not os.path.exists(args.furmark):
        sys.exit(f"FurMark not found at {args.furmark} - pass --furmark")
    profiles = parse_gpu_profiles(args.profiles)
    if args.only:
        wanted = [n.strip() for n in args.only.split(";") if n.strip()]
        bad = [n for n in wanted if n not in profiles]
        if bad:
            sys.exit(f"unknown profile(s): {', '.join(bad)}")
        profiles = {n: profiles[n] for n in wanted}
    if args.final not in parse_gpu_profiles(args.profiles):
        sys.exit(f"--final '{args.final}' is not a profile")
    all_profiles = parse_gpu_profiles(args.profiles)
    print(f"stress  : {', '.join(profiles)}  ({args.stress_seconds}s each, "
          f"~{len(profiles) * (args.stress_seconds + args.gpu_settle + 20) / 60:.0f} min)\n"
          "Do not use the PC while this runs. F8 aborts.\n")
    keep_awake()
    start_abort_listener()
    sleep_abortable(5)
    os.makedirs(RESULTS_DIR, exist_ok=True)
    new = not os.path.exists(STRESS_CSV)
    fields = ["timestamp", "profile", "seconds", "exit", "gpu_clock_mhz", "gpu_clock_min_mhz",
              "gpu_mem_mhz", "gpu_power_w", "gpu_temp_c", "driver_errors", "verdict"]
    results = []
    try:
        for name, spec in profiles.items():
            print(f"=== {name} ===")
            apply_gpu_profile(args, spec)
            cmd = [args.furmark, "--demo", "furmark-gl", "--benchmark",
                   "--width", str(args.width), "--height", str(args.height),
                   "--max-time", str(args.stress_seconds), "--no-score-box",
                   "--gpu-index", str(args.gpu_index)]
            if args.artifact_scanner:
                cmd.append("--artifact-scanner")
            t0 = time.time()
            sampler = GpuSampler(args.gpu_index, min_util=50)
            sampler.start()
            exit_code = "timeout"
            try:
                p = subprocess.Popen(cmd, cwd=os.path.dirname(args.furmark),
                                     stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                deadline = time.time() + args.stress_seconds + 90
                while p.poll() is None and time.time() < deadline:
                    sleep_abortable(1)
                if p.poll() is None:
                    p.kill()
                else:
                    exit_code = p.returncode
            finally:
                tele = sampler.stop()
            errs = count_driver_errors(time.time() - t0 + 10)
            ok = exit_code == 0 and errs == 0 and bool(tele) and tele["gpu_samples"] >= args.stress_seconds * 0.5
            res = {"timestamp": time.strftime("%Y%m%d-%H%M%S"), "profile": name,
                   "seconds": args.stress_seconds, "exit": exit_code, **tele,
                   "driver_errors": errs, "verdict": "PASS" if ok else "FAIL"}
            results.append(res)
            with open(STRESS_CSV, "a", newline="", encoding="utf-8") as f:
                w = csv.DictWriter(f, fieldnames=fields, extrasaction="ignore", restval="")
                if new:
                    w.writeheader()
                    new = False
                w.writerow(res)
            print(f"  {res['verdict']}: exit {exit_code}, driver errors {errs}, "
                  + (f"core {tele['gpu_clock_mhz']} MHz (5th pct {tele['gpu_clock_min_mhz']}), "
                     f"{tele['gpu_power_w']} W, max {tele['gpu_temp_c']}C" if tele else "no telemetry"))
            sleep_abortable(args.cooldown)
    except KeyboardInterrupt as e:
        print(f"\nstopped: {e}")
    finally:
        abort.clear()
        try:
            subprocess.run(["taskkill", "/F", "/IM", "furmark.exe"], capture_output=True)
            apply_gpu_profile(args, all_profiles[args.final])
            print(f"\nGPU left on profile '{args.final}'.")
        except BaseException as e:
            print(f"\nWARNING: could not restore the GPU profile automatically: {e}")
    if results:
        print(f"\n{'profile':<12}{'verdict':>8}{'core MHz':>10}{'5th pct':>9}{'power W':>9}{'max C':>7}{'errors':>8}")
        for r in results:
            print(f"{r['profile']:<12}{r['verdict']:>8}{r.get('gpu_clock_mhz', '-'):>10}"
                  f"{r.get('gpu_clock_min_mhz', '-'):>9}{r.get('gpu_power_w', '-'):>9}"
                  f"{r.get('gpu_temp_c', '-'):>7}{r['driver_errors']:>8}")
        print(f"\nsaved to {STRESS_CSV}")
    return 0


def cmd_test_console(args):
    """Check the console handling in ~10s before committing to a long sweep."""
    from pynput.keyboard import Controller
    start_abort_listener()
    print("Test 1 of 2: leave the console CLOSED. Switch to CS2 now...")
    sleep_abortable(6)
    focus_game()
    send_console_command(Controller(), "echo SWEEP_CONSOLE_OK", args.console_state, leave_open=True)
    print("-> console should now be OPEN and show SWEEP_CONSOLE_OK.")
    print("\nTest 2 of 2: leave the console OPEN (as is). Next attempt in 8s...")
    sleep_abortable(8)
    focus_game()
    send_console_command(Controller(), "echo SWEEP_CONSOLE_OK_2", args.console_state, leave_open=True)
    print("-> console should still be OPEN and now also show SWEEP_CONSOLE_OK_2.")
    print("If a test typed into the game instead, try --console-state open or closed.")
    return 0


def cmd_apply(args):
    require_admin()
    config = "default" if args.cpu is None else f"cpu{args.cpu}"
    apply_config(args.device, config, args.restart, args.settle)
    print(f"applied: {config}" + ("" if args.restart == "pnputil" else "  (reboot to take effect)"))
    return 0


def cmd_reset(args):
    require_admin()
    clear_policy(args.device)
    if args.restart == "pnputil":
        restart_device(args.device, args.settle)
    print("policy removed" + ("" if args.restart == "pnputil" else "  (reboot to take effect)"))
    return 0


def cmd_bench(args):
    require_admin()
    check_presentmon(args)
    start_abort_listener()
    countdown()
    try:
        for i in range(args.warmups):
            print(f"warmup {i + 1}/{args.warmups}")
            run_one_benchmark(args, args.group, args.config, 0, capture=False)
        for i in range(args.runs):
            run_valid(args, args.group, args.config, i + 1)
    except KeyboardInterrupt as e:
        print(f"\nstopped: {e}")
    return 0


def add_bench_args(p):
    p.add_argument("--command", default=DEFAULT_COMMAND, help="console command that starts the benchmark map")
    p.add_argument("--presentmon", default=DEFAULT_PRESENTMON)
    p.add_argument("--game-process", default="cs2.exe")
    p.add_argument("--window", type=int, default=150,
                   help="seconds PresentMon records per run (must cover map load + the whole benchmark)")
    p.add_argument("--duration", type=int, default=100,
                   help="seconds of detected gameplay analyzed per run (keep identical for all runs)")
    p.add_argument("--gate", type=int, default=250,
                   help="frames/second a second must reach to count as gameplay (menus ~120, loading <30)")
    p.add_argument("--console-state", choices=["esc", "closed", "open"], default="esc",
                   help="how to reach an open console (esc works whether it starts open or closed)")
    p.add_argument("--retries", type=int, default=1, help="retries when a run never reached gameplay")
    p.add_argument("--load-wait", type=int, default=5, help="seconds to wait after the map command before capturing")
    p.add_argument("--tail", type=int, default=5, help="seconds to wait after capture ends")
    p.add_argument("--runs", type=int, default=3, help="captured runs per config")
    p.add_argument("--warmups", type=int, default=2, help="uncaptured runs before measuring")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)

    sub.add_parser("list", help="list candidate PCI devices").set_defaults(fn=cmd_list)

    def add_unattended_args(p):
        p.add_argument("--settle", type=int, default=15, help="seconds to wait after a device restart")
        p.add_argument("--boot-wait", type=int, default=45, help="seconds to let CS2 settle at the menu after launch")
        p.add_argument("--boot-timeout", type=int, default=180, help="give up if the CS2 window never appears")
        p.add_argument("--relaunch-warmups", type=int, default=1, help="uncaptured runs after each relaunch")
        p.add_argument("--launch-args", default="", help="CS2 launch options, e.g. '-novid'")
        p.add_argument("--apply-winner", action="store_true",
                       help="when the sweep ends with a CLEAR WIN, leave that policy applied")

    p = sub.add_parser("sweep", help="automated default + per-CPU sweep for one device")
    p.add_argument("--device", required=True, help="InstanceId from 'list'")
    p.add_argument("--tag", required=True, help="short group name, e.g. nic, usb, nvme")
    p.add_argument("--cpus", default="0-7", help="e.g. 0-7 or 0,2,4")
    p.add_argument("--restart", choices=["pnputil", "none"], default="pnputil")
    p.add_argument("--relaunch", action="store_true",
                   help="close and relaunch CS2 for every config (fully unattended; needed for GPUs)")
    add_unattended_args(p)
    add_bench_args(p)
    p.set_defaults(fn=cmd_sweep)

    p = sub.add_parser("proc", help="unattended CS2 process affinity/priority sweep")
    p.add_argument("--configs", default="all;1-7;2-7;0-6;all@high;1-7@high",
                   help="';'-separated: CPUs[@priority], e.g. 'all;1-7;2-7@high'. 'all' is the baseline")
    p.add_argument("--tag", default="proc")
    p.add_argument("--restart-game", choices=["none", "config", "run"], default="none",
                   help="none: one CS2 session; config: relaunch CS2 per config; "
                        "run: relaunch before every run (new process gets the affinity at spawn)")
    add_unattended_args(p)
    add_bench_args(p)
    p.set_defaults(fn=cmd_proc)

    p = sub.add_parser("isolate", help="unattended sweep: pin all OTHER processes away from the game's cores")
    p.add_argument("--configs", default="all;0:1-7;0-1:2-7;0-1:all;0-3:4-7",
                   help="';'-separated 'bgCPUs:gameCPUs[@prio]', e.g. '0-1:2-7'. 'all' = no changes (baseline)")
    p.add_argument("--keep", default="dwm.exe;audiodg.exe",
                   help="';'-separated process names to leave untouched")
    p.add_argument("--tag", default="isolate")
    p.add_argument("--restart-game", choices=["none", "config", "run"], default="none",
                   help="none: one CS2 session; config: relaunch CS2 per config; "
                        "run: relaunch before every run (new process gets the affinity at spawn)")
    add_unattended_args(p)
    add_bench_args(p)
    p.set_defaults(fn=cmd_isolate)

    p = sub.add_parser("winset", help="unattended Windows settings sweep: Game Mode x CS2 affinity "
                                      "(HAGS is reboot-only: run once per HAGS state)")
    p.add_argument("--configs", default="gm1;gm0;gm1+1-7@high;gm0+1-7@high",
                   help="';'-separated gm0|gm1[+CPUs@prio], e.g. 'gm1;gm0;gm1+1-7@high'")
    p.add_argument("--tag", help="results group (default: winset-hags<on|off>)")
    p.add_argument("--restart-game", choices=["config", "run"], default="run")
    add_unattended_args(p)
    add_bench_args(p)
    p.set_defaults(fn=cmd_winset)

    sub.add_parser("unpin", help="emergency reset: give every process all CPUs").set_defaults(fn=cmd_unpin)

    p = sub.add_parser("limiter-snapshot", help="save RTSS's current profile state (one per limiter mode)")
    p.add_argument("--name", required=True, choices=["off", "async", "front", "frontnp", "back", "reflex"])
    p.add_argument("--cap", type=int, help="the fps limit currently set in RTSS (not needed for 'off')")
    p.add_argument("--rtss-dir", default=DEFAULT_RTSS_DIR)
    p.set_defaults(fn=cmd_limiter_snapshot)

    p = sub.add_parser("limiter", help="unattended frame limiter comparison (RTSS modes vs in-game fps_max)")
    p.add_argument("--configs", default="uncapped;ingame;async;front;back;reflex",
                   help="';'-separated subset of: " + ", ".join(LIMITER_CONFIGS))
    p.add_argument("--cap", default="237",
                   help="fps cap used by every limiter; a list like 237,400 runs a full sweep per cap, back to back")
    p.add_argument("--rtss-dir", default=DEFAULT_RTSS_DIR)
    p.add_argument("--tag", help="results group (default: limiter-<cap>)")
    p.add_argument("--restart-game", choices=["config", "run"], default="config")
    p.add_argument("--ingame-method", choices=["launch", "console", "both", "rebind"], default="rebind",
                   help="how the in-game fps_max cap is set: launch option (+fps_max N, set at game start), "
                        "console (typed after the map loads; did NOT take effect on this PC), both, or rebind "
                        "(binds F9 to fps_max N, then taps F9 for ~25 s so the cap is re-applied AFTER the "
                        "map's own 'fps_max 0' runs; needs no map patching)")
    p.add_argument("--no-baseline", action="store_true",
                   help="do not auto-add the 'uncapped' config (use when adding configs to an existing group)")
    add_unattended_args(p)
    add_bench_args(p)
    p.set_defaults(fn=cmd_limiter)

    p = sub.add_parser("gpu", help="FULLY UNATTENDED GPU sweep (relaunches CS2 itself)")
    p.add_argument("--device", help="GPU InstanceId (auto-detected if you have one GPU)")
    p.add_argument("--cpus", default="0,3,6", help="CPUs to test besides default, e.g. 0,3,6 or 0-7")
    add_unattended_args(p)
    add_bench_args(p)
    p.set_defaults(fn=cmd_gpu)

    def add_gpuoc_args(p):
        p.add_argument("--profiles", default="default=1;uv=2;uvmem=3",
                       help="';'-separated name=spec. spec = MSI Afterburner profile slot (1-5) or "
                            "cmd:<shell command>. 'default' is required (your stock/reference state). "
                            "e.g. 'default=1;uv=2;uvmem=3' or 'default=1;uv=2;pl150=cmd:nvidia-smi -pl 150'")
        p.add_argument("--afterburner", default=DEFAULT_AFTERBURNER, help="path to MSIAfterburner.exe")
        p.add_argument("--gpu-settle", type=int, default=5, help="seconds to wait after switching a profile")
        p.add_argument("--gpu-index", type=int, default=0, help="nvidia-smi GPU index")
        p.add_argument("--final", default="default",
                       help="profile to leave the GPU on afterwards (default: 'default'; use your daily "
                            "profile name to end on that instead)")

    p = sub.add_parser("gpuoc", help="GPU overclock/undervolt A/B on CS2: 1%% lows + clocks/power/temp")
    add_gpuoc_args(p)
    p.add_argument("--tag", default="gpuoc")
    add_unattended_args(p)
    add_bench_args(p)
    p.set_defaults(fn=cmd_gpuoc)

    p = sub.add_parser("gpuoc-stress", help="FurMark stability pass for each GPU profile")
    add_gpuoc_args(p)
    p.add_argument("--furmark", default=DEFAULT_FURMARK, help="path to furmark.exe")
    p.add_argument("--only", help="';'-separated subset of profiles to stress (default: all)")
    p.add_argument("--stress-seconds", type=int, default=300)
    p.add_argument("--cooldown", type=int, default=60, help="seconds between profiles")
    p.add_argument("--width", type=int, default=1920)
    p.add_argument("--height", type=int, default=1080)
    p.add_argument("--artifact-scanner", action="store_true", help="enable FurMark's artifact scanner")
    p.set_defaults(fn=cmd_gpuoc_stress)

    p = sub.add_parser("apply", help="set (or with no --cpu, clear) a policy")
    p.add_argument("--device", required=True)
    p.add_argument("--cpu", type=int)
    p.add_argument("--restart", choices=["pnputil", "none"], default="none")
    p.add_argument("--settle", type=int, default=8)
    p.set_defaults(fn=cmd_apply)

    p = sub.add_parser("reset", help="remove the policy from a device")
    p.add_argument("--device", required=True)
    p.add_argument("--restart", choices=["pnputil", "none"], default="none")
    p.add_argument("--settle", type=int, default=8)
    p.set_defaults(fn=cmd_reset)

    p = sub.add_parser("bench", help="benchmark the current system state (for reboot-required devices)")
    p.add_argument("--group", required=True, help="e.g. nvme")
    p.add_argument("--config", required=True, help="label for this state, e.g. cpu3 or default")
    add_bench_args(p)
    p.set_defaults(fn=cmd_bench)

    p = sub.add_parser("test-console", help="10-second check that typing into the CS2 console works")
    p.add_argument("--console-state", choices=["esc", "closed", "open"], default="esc")
    p.set_defaults(fn=cmd_test_console)

    p = sub.add_parser("report", help="summarize results/runs.csv")
    p.add_argument("--group")
    p.add_argument("--since", help="only runs at/after this timestamp, e.g. 20261007-2254")
    p.set_defaults(fn=cmd_report)

    args = ap.parse_args()
    sys.exit(args.fn(args))


if __name__ == "__main__":
    main()
