"""New process lifecycle checks only, not a physical MHD validation run."""
from pathlib import Path
import json
import subprocess
import time

ROOT = Path(__file__).resolve().parents[1]
BIN = ROOT / 'native/mhd'
BASE = ROOT / '.runtime/mhd-launcher-check'
BASE.mkdir(parents=True, exist_ok=True)
template = (ROOT / 'assets/research/earth-pressure-pulse.in').read_text()
checks = []


def start(name, parameter):
    job = BASE / (name + '-' + str(time.time_ns()))
    job.mkdir()
    (job / 'PARAM.in').write_text(parameter, encoding='utf-8')
    process = subprocess.Popen([str(BIN / 'mhd_launcher.exe'), str(job),
                                str(BIN / 'BATSRUS.exe'), str(BIN / 'PostIDL.exe')])
    return job, process


def check(ok, name):
    checks.append({'name': name, 'passed': bool(ok)})
    print(('PASS' if ok else 'FAIL'), name, flush=True)


# Deliberately coarse, two physical substeps: exercises files/process contracts.
# These fields must never be bundled as the pressure-pulse scientific result.
quick = template.replace('200\t\tMaxIteration', '1\t\tMaxIteration')
quick = quick.replace('1200\t\t', '3\t\t').replace('600.0\t\t', '0.1\t\t').replace('1800.0\t\t', '0.2\t\t')
quick = quick.replace('0.8\t\tResolution\ninitial', '3.2\t\tResolution\ninitial')
job, process = start('complete', quick)
code = process.wait(timeout=45)
status = json.loads((job / 'status.json').read_text())
check(code == 0 and status['state'] == 'complete' and status['frames'] >= 2
      and (job / 'BATSRUS.DONE').exists(), 'Real solver DONE and complete PostIDL outputs publish success')

job, process = start('cancel', template)
deadline = time.monotonic() + 15
while not (job / 'status.json').exists() and time.monotonic() < deadline:
    time.sleep(0.05)
(job / 'cancel.request').write_text('cancel')
process.wait(timeout=15)
status = json.loads((job / 'status.json').read_text())
check(status['state'] == 'cancelled' and status['exit_code'] == 125
      and not (job / 'BATSRUS.DONE').exists(), 'Cancellation terminates its solver and never publishes completed science frames')

job, process = start('failure', '#INVALID_INPUT_FOR_LIFECYCLE_TEST\n#END\n')
process.wait(timeout=15)
status = json.loads((job / 'status.json').read_text())
check(status['state'] == 'failed' and status['exit_code'] != 0,
      'Fortran abort with zero OS exit is rejected when scientific DONE marker is absent')

result = {'passed': sum(c['passed'] for c in checks),
          'failed': sum(not c['passed'] for c in checks), 'checks': checks,
          'scope': 'New native process/DONE/postprocess/cancel/failure lifecycle only; coarse fixture outputs are not physical validation'}
(ROOT / 'docs/validation/mhd-launcher-results.json').write_text(json.dumps(result, indent=2), encoding='utf-8')
raise SystemExit(0 if result['failed'] == 0 else 1)
