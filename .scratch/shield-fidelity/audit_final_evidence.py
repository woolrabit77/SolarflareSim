"""Check saved-artifact consistency without rerunning scientific experiments."""
import csv
import datetime as dt
import hashlib
import json
import math
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
V = ROOT / 'docs/validation'
R = V / 'shield-reference'
read = lambda path: json.loads(path.read_text(encoding='utf-8-sig'))
cp = read(R / 'checkpoint.json')
analysis = read(R / 'analysis.json')
reference = read(R / 'reference.json')['shield_experiment']
tests = read(V / 'shield-fidelity-regression-20261026/results.json')
release = read(V / 'shield-fidelity-release.json')
max_delta = 0.0


def equivalent(a, b):
    global max_delta
    if isinstance(a, dict):
        return isinstance(b, dict) and a.keys() == b.keys() and all(equivalent(a[k], b[k]) for k in a)
    if isinstance(a, list):
        return isinstance(b, list) and len(a) == len(b) and all(equivalent(x, y) for x, y in zip(a, b))
    if isinstance(a, bool) or a is None or isinstance(a, str):
        return type(a) is type(b) and a == b
    if isinstance(a, (int, float)) and isinstance(b, (int, float)):
        if isinstance(a, int):
            return a == b
        if a != b:
            max_delta = max(max_delta, abs(a - b) / max(abs(a), abs(b)))
        return math.isclose(a, b, rel_tol=5e-15, abs_tol=1e-16)
    return a == b


assert {p.name for p in (ROOT / 'tests').glob('*.gd')} == {r['test'] for r in tests}
log_folder = V / 'shield-fidelity-regression-20261026'
for row in tests:
    name = row.get('refined_log', row.get('repaired_log', Path(row['test']).stem + '.log'))
    log = (log_folder / name).read_text(encoding='utf-8-sig')
    assert row['summary'] in log, (row['test'], name)
    assert 'SCRIPT ERROR' not in log, name
    assert row['exit_code'] == (0 if row['passed'] else 1), row['test']

rows = cp['results']
assert len(rows) == analysis['cells'] == 95
assert int(cp['total']) - len(rows) == analysis['unfinished_cells'] == 1645
assert len({(r['geometry'], r['distance_m'], r['level'], r['moment'], r['field_model'], r['measurement_kind'], r['seed'], bool(r.get('comparison'))) for r in rows}) == len(rows)
assert equivalent(rows, analysis['source_checkpoint']['results'])
assert equivalent(rows, reference['cells'])
assert analysis['run_status']['checkpoint_sha256'] == hashlib.sha256((R / 'checkpoint.json').read_bytes()).hexdigest()
assert analysis['run_status']['status'] == 'interrupted'
assert cp['complete'] is False and cp['cancelled'] is False
assert cp['spec']['seeds'] == 5 and cp['spec']['target_crossings'] == 400 and cp['spec']['tracers'] == 300
for row in rows:
    assert not row.get('error')
    assert row['expected_seeds'] == 5 and not row['preview']
    assert 1 <= len(row['attempts']) <= 3
    assert row['final_dt_s'] == row['attempts'][-1]['dt_s']
    ratio = row['overflow_retired'] / (row['off_crossings'] + row['on_crossings'])
    assert math.isclose(ratio, row['retirement_ratio'], rel_tol=5e-15)
    assert row['numerically_reliable'] == (ratio <= 0.05)
for point in analysis['summary']:
    assert point['eligible_minimum'] == (not point['preview'] and point['excluded_numerical_cells'] == 0 and point['error_cells'] == 0 and point['seeds'] >= point['expected_seeds'])
for name, count in [('reference-cells.csv', 95), ('theory-selected.csv', 114), ('theory-original.csv', 192)]:
    with (R / name).open(encoding='utf-8-sig', newline='') as handle:
        assert len(list(csv.DictReader(handle))) == count, name
for path, expected in cp['code_fingerprints'].items():
    assert hashlib.sha256((ROOT / path).read_bytes()).hexdigest() == expected, path
for path, expected in release['native_dll_sha256'].items():
    assert hashlib.sha256((ROOT / path).read_bytes()).hexdigest() == expected, path
assert hashlib.sha256((ROOT / 'build/SolarWindLab.exe').read_bytes()).hexdigest() == release['exe_sha256']
assert all(record['exit_code'] == 0 and not record['stderr'] for record in release['startup'].values())
assert len(read(V / 'shield-fidelity-fields.json')['checks']) == 38
assert read(V / 'shield-fidelity-fields.json')['failed'] == 1

report = {
    'recorded_utc': dt.datetime.now(dt.timezone.utc).isoformat(),
    'scope': 'saved evidence and artifact consistency; no scientific tests or particle cells rerun',
    'evidence_checks_passed': True,
    'test_files': len(tests),
    'executed_pass_files': sum(r['passed'] and not r['expected_skip'] for r in tests),
    'headless_skips': sum(r['expected_skip'] for r in tests),
    'failed_physical_test_files': sum(not r['passed'] for r in tests),
    'completed_cells': len(rows),
    'numerically_reliable_cells': sum(r['numerically_reliable'] for r in rows),
    'excluded_cells': sum(not r['numerically_reliable'] for r in rows),
    'unfinished_cells': analysis['unfinished_cells'],
    'original_checkpoint_preserved_sha256': analysis['run_status']['checkpoint_sha256'],
    'json_roundtrip_max_relative_delta': max_delta,
    'json_roundtrip_relative_tolerance': 5e-15,
    'json_roundtrip_absolute_tolerance': 1e-16,
    'why_numeric_tolerance': 'Godot JSON decimal formatting changed eta_energy_pct 0.00015600042304608763 to 0.00015600042304608 (absolute difference 7.64e-18); original checkpoint bytes and integral counts remain exact',
    'initial_audit_correction': 'Exact row equality and then a relative-only comparison failed on JSON decimal formatting. The artifact comparison now also permits a 1e-16 absolute serialization difference; physical tests and their tolerances were unchanged.',
    'core_fingerprint_count': len(cp['code_fingerprints']),
    'build_hashes_match': True,
    'reference_terminal_state': 'interrupted; exact stop time/cause unverified',
    'known_limitations': ['inner gate criterion failed', 'only 95 of 1740 particle cells saved', 'no observed normal six-hour termination', 'rendered/interactive use unverified'],
}
(V / 'shield-fidelity-final-audit.json').write_text(json.dumps(report, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
print(json.dumps(report, ensure_ascii=False))
