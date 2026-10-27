"""Record a stopped reference run without altering its original checkpoint."""
import datetime as dt
import hashlib
import json
import subprocess
from pathlib import Path

root = Path(__file__).resolve().parents[2]
folder = root / 'docs/validation/shield-reference'
checkpoint_path = folder / 'checkpoint.json'
checkpoint_bytes = checkpoint_path.read_bytes()
checkpoint = json.loads(checkpoint_bytes.decode('utf-8-sig'))
plan = json.loads((folder / 'plan.json').read_text(encoding='utf-8-sig'))
observed = dt.datetime.now(dt.timezone.utc)
if observed.timestamp() <= plan['deadline_utc_s']:
    raise SystemExit('The original wall-clock budget has not expired.')
probe = subprocess.run(
    ['powershell.exe', '-NoProfile', '-Command',
     "$ErrorActionPreference='Stop'; @(Get-Process -ErrorAction Stop | Where-Object { $_.ProcessName -like '*Godot*' }).Count"],
    capture_output=True, text=True, check=True)
process_count = int(probe.stdout.strip())
if process_count:
    raise SystemExit('A Godot process still exists; inspect it before finalizing.')
if checkpoint.get('complete') or checkpoint.get('cancelled'):
    raise SystemExit('The checkpoint already records a terminal runner state.')
for path, expected in checkpoint['code_fingerprints'].items():
    if hashlib.sha256((root / path).read_bytes()).hexdigest() != expected:
        raise SystemExit(f'Core fingerprint changed: {path}')
status = {
    'status': 'interrupted',
    'finalized_utc': observed.isoformat(),
    'observed_godot_process_count': process_count,
    'unified_exec_session_id': 65121,
    'unified_exec_observation': 'write_stdin returned Unknown process id 65121',
    'monitor_observation': 'exec cell 198 not found after an observation timeout',
    'checkpoint_sha256': hashlib.sha256(checkpoint_bytes).hexdigest(),
    'checkpoint_last_write_utc': dt.datetime.fromtimestamp(checkpoint_path.stat().st_mtime, dt.timezone.utc).isoformat(),
    'checkpoint_elapsed_s': checkpoint['elapsed_s'],
    'completed_cells': len(checkpoint['results']),
    'total_cells': int(checkpoint['total']),
    'unfinished_cells': int(checkpoint['total']) - len(checkpoint['results']),
    'first_started_utc': dt.datetime.fromtimestamp(plan['first_started_utc_s'], dt.timezone.utc).isoformat(),
    'deadline_utc': dt.datetime.fromtimestamp(plan['deadline_utc_s'], dt.timezone.utc).isoformat(),
    'original_budget_expired': True,
    'runner_done_observed': False,
    'actual_stop_time_utc': None,
    'stop_cause': 'unverified',
    'duration_scope': 'elapsed_s is the last durable checkpoint value; actual final runtime and stop time are unverified',
    'checkpoint_preserved': True,
    'decision': 'Preserve completed cells and finalize reports; do not restart after the original absolute six-hour deadline.',
}
(folder / 'run-status.json').write_text(json.dumps(status, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
logs = folder / 'execution-logs'
logs.mkdir(exist_ok=True)
for name in ['reference-engine.log', 'reference-output.log', 'reference-wrapper.log']:
    (logs / name).write_bytes((root / '.scratch/shield-fidelity' / name).read_bytes())
assert checkpoint_path.read_bytes() == checkpoint_bytes
print(json.dumps({'status': status['status'], 'cells': status['completed_cells'], 'elapsed_s': status['checkpoint_elapsed_s'], 'checkpoint_preserved': True}))
