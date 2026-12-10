"""Run a y-cruncher stress test while logging HWiNFO sensors (shared memory) every second.

usage: python ycruncher_hwinfo.py <tag> [seconds]
writes results/cpu-<tag>-hwinfo.csv and results/cpu-<tag>-ycruncher.log, prints a summary.
HWiNFO must be running with Shared Memory Support enabled.
"""
import ctypes, ctypes.wintypes as w, struct, sys, time, csv, subprocess, statistics, os, re

YC = os.environ.get("YCRUNCHER", r"C:\Tools\y-cruncher\y-cruncher.exe")  # set YCRUNCHER to your y-cruncher.exe
REPO = os.path.dirname(os.path.abspath(__file__))  # logs go to oc\results\
os.makedirs(os.path.join(REPO, "results"), exist_ok=True)
k = ctypes.windll.kernel32
k.OpenFileMappingW.restype = w.HANDLE
k.MapViewOfFile.restype = ctypes.c_void_p

WANT = [
    "CPU (Tctl/Tdie)", "CPU Core Voltage (SVI2 TFN)", "CPU Core VID (Effective)", "Average Effective Clock",
    "CPU PPT", "CPU TDC", "CPU EDC", "CPU PPT Limit", "CPU TDC Limit", "CPU EDC Limit", "CPU Package Power",
] + [f"Core {i} VID" for i in range(8)] + [f"Core {i} Effective Clock" for i in range(8)] + [f"Core {i} T0 Effective Clock" for i in range(8)]


def snapshot():
    h = k.OpenFileMappingW(0x0004, False, "Global\\HWiNFO_SENS_SM2")
    if not h:
        return None
    base = k.MapViewOfFile(h, 0x0004, 0, 0, 0)
    try:
        sig, ver, rev, poll, off_s, sz_s, n_s, off_e, sz_e, n_e = struct.unpack("<IIIqIIIIII", ctypes.string_at(base, 44))
        out = {}
        for i in range(n_e):
            b = ctypes.string_at(base + off_e + i * sz_e, sz_e)
            lbl = b[140:268].split(b"\0")[0].decode("latin-1")
            if lbl in WANT and lbl not in out:
                out[lbl] = struct.unpack("<d", b[284:292])[0]
        return out
    finally:
        k.UnmapViewOfFile(ctypes.c_void_p(base)); k.CloseHandle(h)


def main():
    tag = sys.argv[1] if len(sys.argv) > 1 else "test"
    secs = int(sys.argv[2]) if len(sys.argv) > 2 else 300
    csv_path = os.path.join(REPO, "results", f"cpu-{tag}-hwinfo.csv")
    log_path = os.path.join(REPO, "results", f"cpu-{tag}-ycruncher.log")
    if snapshot() is None:
        sys.exit("HWiNFO shared memory not available - start HWiNFO with Shared Memory Support on")

    rows = []
    def sample(phase):
        s = snapshot() or {}
        s["t"] = round(time.time() - t0, 1); s["phase"] = phase
        rows.append(s)

    t0 = time.time()
    for _ in range(10):                      # idle reference
        sample("idle"); time.sleep(1)
    with open(log_path, "w", encoding="utf-8", errors="replace") as lf:
        p = subprocess.Popen([YC, "skip-warnings", "pause:0", "stress", f"-D:60", f"-TL:{secs}"],
                             cwd=os.path.dirname(YC), stdout=lf, stderr=subprocess.STDOUT, stdin=subprocess.DEVNULL)
        print(f"y-cruncher stress started for {secs}s (pid {p.pid})", flush=True)
        while p.poll() is None and time.time() - t0 < secs + 90:
            sample("load"); time.sleep(1)
        if p.poll() is None:
            p.kill()
    for _ in range(5):
        sample("after"); time.sleep(1)

    cols = ["t", "phase"] + WANT
    with open(csv_path, "w", newline="") as f:
        wr = csv.DictWriter(f, fieldnames=cols, extrasaction="ignore"); wr.writeheader(); wr.writerows(rows)

    text = open(log_path, encoding="utf-8", errors="replace").read()
    errs = re.findall(r"(?im)^.*(error|fail|mismatch|unstable|instability).*$", text)
    load = [r for r in rows if r["phase"] == "load"][15:]   # skip ramp-up
    def med(key):
        v = [r[key] for r in load if key in r]
        return statistics.median(v) if v else float("nan")
    def mx(key):
        v = [r[key] for r in rows if key in r]
        return max(v) if v else float("nan")
    print(f"\n=== {tag}: {len(load)} s of steady load ===")
    print(f"avg effective clock  {med('Average Effective Clock'):7.0f} MHz")
    print(f"core VID (effective) {med('CPU Core VID (Effective)'):7.3f} V   SVI2 core voltage {med('CPU Core Voltage (SVI2 TFN)'):.3f} V")
    print(f"per-core VID         " + " ".join(f"{med(f'Core {i} VID'):.3f}" for i in range(8)))
    print(f"per-core eff clock   " + " ".join(f"{med(f'Core {i} Effective Clock'):.0f}" for i in range(8)))
    print(f"PPT {med('CPU PPT'):.1f} W ({med('CPU PPT Limit'):.0f}% of limit)  TDC {med('CPU TDC'):.1f} A ({med('CPU TDC Limit'):.0f}%)  EDC {med('CPU EDC'):.1f} A ({med('CPU EDC Limit'):.0f}%)")
    print(f"Tctl median {med('CPU (Tctl/Tdie)'):.1f} C, max {mx('CPU (Tctl/Tdie)'):.1f} C")
    print(f"y-cruncher exit {p.returncode}; error-looking lines: {len(errs)}")
    for e in errs[:5]:
        print("   ", e.strip()[:150])
    print(f"log: {log_path}\ncsv: {csv_path}")


if __name__ == "__main__":
    main()
