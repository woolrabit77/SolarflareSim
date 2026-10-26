from pathlib import Path
path = Path('.scratch/shield-lab/run_regressions.ps1')
text = path.read_text(encoding='utf-8-sig')
text = text.replace("shield-regression-20261026", "shield-fidelity-regression-20261026")
Path('.scratch/shield-fidelity/run_regressions.ps1').write_text(text, encoding='utf-8-sig')
