#!/usr/bin/env python3
"""Measure FinderPath CPU time and RSS without third-party packages."""
import argparse, json, subprocess, time
from pathlib import Path
p = argparse.ArgumentParser()
p.add_argument('--seconds', type=float, default=30)
p.add_argument('--output', default='build/performance.json')
a = p.parse_args()
pid = subprocess.check_output(['pgrep', '-x', 'FinderPath'], text=True).strip()
if not pid.isdigit():
    raise SystemExit('Exactly one FinderPath process must be running.')
def read():
    cpu, rss = subprocess.check_output(['ps', '-p', pid, '-o', 'time=,rss='], text=True).split()
    parts = cpu.split(':')
    seconds = float(parts[-1]) + int(parts[-2]) * 60
    if len(parts) == 3:
        seconds += int(parts[0]) * 3600
    return seconds, int(rss)
before = read()
start = time.monotonic()
time.sleep(max(1, a.seconds))
after = read()
elapsed = time.monotonic() - start
result = {'pid': int(pid), 'elapsed_seconds': elapsed, 'cpu_seconds': after[0] - before[0],
          'cpu_percent_one_core': 100 * (after[0] - before[0]) / elapsed,
          'rss_mib': after[1] / 1024, 'cpu_time_resolution_seconds': 0.01,
          'note': 'RSS includes shared pages; physical footprint is measured separately with sample.'}
output = Path(a.output)
output.parent.mkdir(parents=True, exist_ok=True)
output.write_text(json.dumps(result, indent=2) + '\n')
print(json.dumps(result, indent=2))
