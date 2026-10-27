"""Refresh copied fidelity evidence and package inventory without rebuilding the EXE."""
import datetime as dt
import hashlib
import json
import shutil
from pathlib import Path

root = Path(__file__).resolve().parents[2]
package = root / 'build'
docs = ['SHIELD_FIDELITY_RESULT.md', 'SHIELD_REFERENCE_RUN.md', 'SHIELD_FIDELITY_AUDIT.md',
        'SHIELD_FIDELITY_REVIEW.md', 'SHIELD_FIDELITY_VALIDATION.md', 'SHIELD_FIDELITY_TESTS.md',
        'SHIELD_FIDELITY_SPEC.md', 'SHIELD_LAB.md', 'PHYSICS.md']
for name in docs:
    shutil.copy2(root / 'docs' / name, package / 'docs' / name)
for name in ['README.md', 'GLOSSARY.md']:
    shutil.copy2(root / name, package / name)
for name in ['shield-reference', 'shield-fidelity-regression-20261026']:
    shutil.copytree(root / 'docs/validation' / name, package / 'docs/validation' / name, dirs_exist_ok=True)
for path in (root / 'docs/validation').glob('shield-*'):
    if path.is_file():
        shutil.copy2(path, package / 'docs/validation' / path.name)

manifest_path = package / 'package-manifest.json'
manifest = json.loads(manifest_path.read_text(encoding='utf-8-sig'))
paths = set(manifest['files']) | {'README.md', 'GLOSSARY.md', 'docs/PHYSICS.md'}
paths.update(p.relative_to(package).as_posix() for p in (package / 'docs').glob('SHIELD*.md'))
paths.update(p.relative_to(package).as_posix() for p in (package / 'docs/validation').glob('shield-*') if p.is_file())
for name in ['shield-reference', 'shield-fidelity-regression-20261026']:
    paths.update(p.relative_to(package).as_posix() for p in (package / 'docs/validation' / name).rglob('*') if p.is_file())
for name in sorted(paths):
    path = package / name
    if not path.is_file():
        raise SystemExit(f'Package file missing: {name}')
    with path.open('rb') as handle:
        digest = hashlib.file_digest(handle, 'sha256').hexdigest()
    manifest['files'][name] = {'bytes': path.stat().st_size, 'sha256': digest}
audit = json.loads((root / 'docs/validation/shield-fidelity-final-audit.json').read_text(encoding='utf-8'))
manifest['shield_fidelity_delivery'] = {
    'report': 'docs/SHIELD_FIDELITY_RESULT.md',
    'requirements_audit': 'docs/SHIELD_FIDELITY_AUDIT.md',
    'reference': 'docs/SHIELD_REFERENCE_RUN.md',
    'reference_status': audit['reference_terminal_state'],
    'completed_cells': audit['completed_cells'],
    'unfinished_cells': audit['unfinished_cells'],
    'test_files': {'executed_pass': audit['executed_pass_files'], 'headless_skip': audit['headless_skips'], 'failed': audit['failed_physical_test_files']},
    'scope': 'Confined-field/exposure implementation; retained inner-gate failure and interrupted reference; prior rendered captures remain historical.',
}
now = dt.datetime.now(dt.timezone.utc)
manifest['inventory_updated_utc'] = now.isoformat()
manifest['packaged_at'] = now.astimezone(dt.timezone(dt.timedelta(hours=9))).strftime('%Y-%m-%d Asia/Seoul')
manifest['files'] = dict(sorted(manifest['files'].items()))
manifest_path.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
for name in docs:
    assert (root / 'docs' / name).read_bytes() == (package / 'docs' / name).read_bytes()
assert (root / 'docs/validation/shield-reference/checkpoint.json').read_bytes() == (package / 'docs/validation/shield-reference/checkpoint.json').read_bytes()
assert manifest['files']['SolarWindLab.exe']['sha256'] == json.loads((root / 'docs/validation/shield-fidelity-release.json').read_text(encoding='utf-8'))['exe_sha256']
print(f'Package refreshed: {len(paths)} inventoried files, final reports and raw checkpoint copied, existing executable hash retained.')
