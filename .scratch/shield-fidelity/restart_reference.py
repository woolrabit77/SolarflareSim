import json
from pathlib import Path
folder = Path('docs/validation/shield-reference')
previous = json.loads((folder/'initial-capped-window/checkpoint.json').read_text(encoding='utf-8-sig'))
plan = json.loads((folder/'plan.json').read_text(encoding='utf-8-sig'))
plan['prior_attempt_wall_s'] = previous['elapsed_s'] + 30.0
plan['prior_attempt_budget_note'] = '345.48s checkpoint plus one 30s export interval conservatively charged; initial capped-window results archived separately and not mixed'
plan['timing_policy'] = 'no upper measurement-window cap; requested OFF count determines fixed measurement time'
(folder/'plan.json').write_text(json.dumps(plan, ensure_ascii=False, indent=2), encoding='utf-8')
# Only our two old checkpoint files; the preserved copies live in initial-capped-window.
for name in ['checkpoint.json', 'checkpoint.json.bak']:
    path = folder/name
    if path.exists(): path.unlink()
print('Prior attempt budget charged:', plan['prior_attempt_wall_s'])
