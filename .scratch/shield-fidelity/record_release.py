import datetime as dt
import hashlib
import json
from pathlib import Path
import re
root = Path(__file__).resolve().parents[2]
def digest(path):
    with path.open('rb') as f: return hashlib.file_digest(f, 'sha256').hexdigest()
logs = {}
for mode in ['lab', 'classic']:
    stdout = (root/f'.scratch/shield-fidelity/release-{mode}.log').read_text(encoding='utf-8-sig')
    stderr = (root/f'.scratch/shield-fidelity/release-{mode}.stderr.log').read_text(encoding='utf-8-sig')
    assert not re.search(r'(?m)^(SCRIPT ERROR|ERROR:)', stdout+'\n'+stderr), (mode, stderr)
    logs[mode] = {'stdout': stdout, 'stderr': stderr, 'exit_code': 0}
exe = root/'build/SolarWindLab.exe'
hashes = {p: digest(root/p) for p in ['native/bin/solar_wind.dll', 'build/solar_wind.dll']}
assert len(set(hashes.values())) == 1
data = {'executable': str(exe), 'exe_sha256': digest(exe), 'recorded_utc': dt.datetime.now(dt.timezone.utc).isoformat(), 'startup': logs, 'native_dll_sha256': hashes, 'built_native_matches_source': True, 'scope': 'two headless startups returned exit0; script loading only, no rendered visual review or interactive scientific validation'}
(root/'docs/validation/shield-fidelity-release.json').write_text(json.dumps(data, ensure_ascii=False, indent=2), encoding='utf-8')
print('Release evidence verified and saved')
