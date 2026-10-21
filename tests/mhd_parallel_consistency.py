"""New OpenMP mode: compare the same short 3D evolution at 1 and 4 threads.
No old lifecycle tests or existing scientific suites are repeated.
"""
from pathlib import Path
import json
import os
import re
import struct
import subprocess
import time
ROOT = Path(__file__).resolve().parents[1]
base = ROOT / '.runtime/mhd-parallel-check'
base.mkdir(exist_ok=True)
parameter = (ROOT / 'assets/research/earth-pressure-pulse.in').read_text()
parameter = parameter.replace('1200\t\t', '300\t\t')
parameter = parameter.split('\n#TIMEACCURATE\nT\t',1)[0]+'\n#END\n'
runs = []
for threads in [1, 4]:
    folder = base / (str(threads) + '-' + str(time.time_ns()))
    folder.mkdir();(folder / 'PARAM.in').write_text(parameter)
    env = os.environ.copy();env['OMP_NUM_THREADS'] = str(threads)
    env['OMP_WAIT_POLICY'] = 'PASSIVE';env['OMP_STACKSIZE'] = '16M'
    baseline = base / '1-1792328322247188200'
    reused = threads == 1 and (baseline / 'GM/IO2/cut_mhd_1_n00000300_pe0000.idl').exists()
    start = time.monotonic()
    if reused:
        folder = baseline
        elapsed = None
    else:
        with (folder / 'solver.log').open('wb') as log:
            p = subprocess.run([str(ROOT / 'native/mhd/BATSRUS.exe')], cwd=folder, env=env, stdout=log, stderr=subprocess.STDOUT, timeout=600)
        elapsed = time.monotonic() - start
        if p.returncode or not (folder / 'BATSRUS.DONE').exists():
            raise RuntimeError((folder / 'solver.log').read_text(errors='replace')[-3000:])
    raw = (folder / 'GM/IO2/cut_mhd_1_n00000300_pe0000.idl').read_bytes()
    records = []
    for start in range(0, len(raw), 128):
        n = struct.unpack_from('<i', raw, start)[0]
        assert n == 120 and struct.unpack_from('<i', raw, start + 124)[0] == 120
        records.append(struct.unpack_from('<15d', raw, start + 4))
    records.sort(key=lambda r:r[:4])
    fields = [v for r in records for v in r]
    runs.append({'threads': threads, 'wall_s': elapsed, 'reused_existing_completed_300_iteration_snapshot': reused, 'folder': str(folder), 'fields': fields})
    print('New OpenMP check:', threads, 'threads,', round(elapsed, 3) if elapsed is not None else 'reused completed snapshot', 's', flush=True)
assert len(runs[0]['fields']) == len(runs[1]['fields'])
absolute = max(abs(a-b) for a,b in zip(runs[0]['fields'],runs[1]['fields']))
scaled = max(abs(a-b)/max(1.0,abs(a),abs(b)) for a,b in zip(runs[0]['fields'],runs[1]['fields']))
passed = scaled < 1e-10
for run in runs:del run['fields']
result = {'passed': passed, 'max_scaled_difference': scaled, 'max_absolute_mixed_units_difference': absolute,
          'runs': runs, 'scope': 'Same 300-iteration 3D steady initialization at 1 and 4 OpenMP threads. One-thread completed snapshot retained from the time-limited transient attempt, not recalculated. No observed-accuracy or production-speed claim'}
(ROOT / 'docs/validation/mhd-parallel-results.json').write_text(json.dumps(result, indent=2))
print(json.dumps(result), flush=True)
raise SystemExit(0 if passed else 1)
