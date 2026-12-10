"""Step the live Curve Optimizer more negative and stress-test each step.

usage (elevated): python co_search.py -15 -20 -25 -30
Per step: set CO on all cores (live, lost on reboot) -> y-cruncher (BKT SFTv4 FFTv4 N63 VT3) while logging
HWiNFO -> per-core single-thread hash check -> WHEA check. Stops at the first failure and restores the last
passing value. Log: results/co-search.log (flushed after every line, so it survives a crash/reboot).
"""
import subprocess, sys, os, time, statistics, hashlib, ctypes, re
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from ycruncher_hwinfo import snapshot, YC

REPO = os.path.dirname(os.path.abspath(__file__))
os.makedirs(os.path.join(REPO, "results"), exist_ok=True)
LOG = os.path.join(REPO, "results", "co-search.log")
CO_PS1 = os.path.join(REPO, "cpu-co.ps1")
YC_ALGOS = ["BKT", "SFTv4", "FFTv4", "N63", "VT3"]
YC_SECS_PER_TEST = 40
SINGLE_SECS = 15


def log(msg):
    line = f"{time.strftime('%H:%M:%S')} {msg}"
    print(line, flush=True)
    with open(LOG, "a", encoding="utf-8") as f:
        f.write(line + "\n"); f.flush(); os.fsync(f.fileno())


def co(value=None):
    args = ["powershell.exe", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", CO_PS1]
    if value is not None:
        args += ["-Set", str(value)]
    r = subprocess.run(args, capture_output=True, text=True)
    out = (r.stdout + r.stderr).strip()
    if r.returncode != 0:
        raise RuntimeError(out)
    return out


def whea_since(t):
    ms = int((time.time() - t) * 1000) + 5000
    q = f"*[System[Provider[@Name='Microsoft-Windows-WHEA-Logger'] and TimeCreated[timediff(@SystemTime) <= {ms}]]]"
    r = subprocess.run(["wevtutil", "qe", "System", f"/q:{q}", "/c:20", "/rd:true", "/f:text"], capture_output=True, text=True)
    return r.stdout.count("Event[")


HASH_CHILD = r"""
import hashlib, sys, time
data = b'zen3-co-check' * 4096
ref = hashlib.sha256(data).hexdigest()
end = time.time() + float(sys.argv[1]); n = 0
while time.time() < end:
    for _ in range(200):
        if hashlib.sha256(data).hexdigest() != ref:
            print('MISMATCH'); sys.exit(3)
    n += 1
print('OK', n)
"""


def single_core_check():
    k = ctypes.windll.kernel32
    worst = None; peak = 0.0
    for core in range(os.cpu_count()):
        p = subprocess.Popen([sys.executable, "-c", HASH_CHILD, str(SINGLE_SECS)], stdout=subprocess.PIPE, text=True)
        k.SetProcessAffinityMask(int(p._handle), 1 << core)
        clocks = []
        while p.poll() is None:
            s = snapshot() or {}
            c = s.get(f"Core {core} Effective Clock")
            if c: clocks.append(c)
            time.sleep(1)
        out = p.stdout.read().strip()
        if p.returncode != 0 or not out.startswith("OK"):
            return f"core {core} FAILED ({out or p.returncode})", None
        if clocks:
            peak = max(peak, statistics.median(clocks[2:] or clocks))
    return "ok", peak


def ycruncher_step(tag):
    yc_log = os.path.join(REPO, "results", f"cpu-co-search-{tag}-ycruncher.log")
    total = YC_SECS_PER_TEST * len(YC_ALGOS)
    samples = []
    with open(yc_log, "w", encoding="utf-8", errors="replace") as lf:
        p = subprocess.Popen([YC, "skip-warnings", "pause:0", "stress", f"-D:{YC_SECS_PER_TEST}", f"-TL:{total}"] + YC_ALGOS,
                             cwd=os.path.dirname(YC), stdout=lf, stderr=subprocess.STDOUT, stdin=subprocess.DEVNULL)
        t0 = time.time()
        while p.poll() is None and time.time() - t0 < total + 60:
            samples.append(snapshot() or {}); time.sleep(1)
            txt = open(yc_log, encoding="utf-8", errors="replace").read()
            if re.search(r"(?i)\bfailed\b|error detected|mismatch", txt):
                p.kill(); break
        if p.poll() is None:
            p.kill()
    txt = open(yc_log, encoding="utf-8", errors="replace").read()
    passed = len(re.findall(r"Passed", txt))
    failed = re.findall(r"(?im)^.*(?:\bfailed\b|error detected|mismatch).*$", txt)
    load = samples[10:]
    def med(k):
        v = [s[k] for s in load if k in s]
        return statistics.median(v) if v else float("nan")
    def lo(k):
        v = sorted(s[k] for s in load if k in s)
        return v[len(v) // 20] if v else float("nan")   # 5th percentile
    stats = dict(clk=med("Average Effective Clock"), clk_p5=lo("Average Effective Clock"),
                 vid=med("CPU Core VID (Effective)"), svi2=med("CPU Core Voltage (SVI2 TFN)"),
                 ppt=med("CPU PPT"), temp=med("CPU (Tctl/Tdie)"),
                 tmax=max((s.get("CPU (Tctl/Tdie)", 0) for s in samples), default=0))
    return passed, failed, stats


def main():
    steps = [int(x) for x in sys.argv[1:]] or [-15, -20, -25, -30]
    log(f"=== CO search start, steps {steps}; {co()}")
    last_ok = None
    m = re.search(r"CO per core: (.*)", co())
    start_vals = m.group(1) if m else "?"
    for v in steps:
        log(f"--- step CO {v}: {co(v)}")
        t_step = time.time()
        passed, failed, st = ycruncher_step(f"m{abs(v)}")
        log(f"y-cruncher: {passed} passed, {len(failed)} failed | clk med {st['clk']:.0f} MHz, p5 {st['clk_p5']:.0f} | "
            f"VID {st['vid']:.3f} V, SVI2 {st['svi2']:.3f} V | PPT {st['ppt']:.0f} W | Tctl {st['temp']:.1f} C (max {st['tmax']:.1f})")
        sc, peak = ("skipped", None)
        if not failed and passed >= len(YC_ALGOS) - 1:
            sc, peak = single_core_check()
            log(f"single-core check: {sc}" + (f" | best single-core clock {peak:.0f} MHz" if peak else ""))
        whea = whea_since(t_step)
        log(f"WHEA events during step: {whea}")
        ok = not failed and passed >= len(YC_ALGOS) - 1 and sc == "ok" and whea == 0
        log(f"RESULT CO {v}: {'PASS' if ok else 'FAIL'}")
        if not ok:
            break
        last_ok = v
    final = last_ok if last_ok is not None else -10
    log(f"restoring last passing value CO {final}: {co(final)}")
    log(f"=== CO search done. last passing: {last_ok} (started from {start_vals})")


if __name__ == "__main__":
    main()
