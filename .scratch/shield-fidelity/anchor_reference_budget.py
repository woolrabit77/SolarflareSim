import datetime as dt
import json
from pathlib import Path
folder = Path('docs/validation/shield-reference')
old_file = folder/'initial-capped-window/checkpoint.json'
old = json.loads(old_file.read_text(encoding='utf-8-sig'))
plan = json.loads((folder/'plan.json').read_text(encoding='utf-8-sig'))
plan['first_started_utc_s'] = old_file.stat().st_mtime - old['elapsed_s']
plan['deadline_utc_s'] = plan['first_started_utc_s'] + 21600
plan['wall_budget_definition'] = 'absolute six-hour wall clock from first run, including restart and planning gaps'
(folder/'plan.json').write_text(json.dumps(plan, ensure_ascii=False, indent=2), encoding='utf-8')
print('Absolute deadline UTC:', dt.datetime.fromtimestamp(plan['deadline_utc_s'], dt.timezone.utc))
