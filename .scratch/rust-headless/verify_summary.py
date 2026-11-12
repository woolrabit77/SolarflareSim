"""Replay 08 Godot oracles and preserve original inputs and earlier fixtures."""
from pathlib import Path
import hashlib,json,subprocess,sys
ROOT=Path(__file__).resolve().parents[2]
OUT=ROOT/'docs/rust-headless/evidence'
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
original=json.loads((OUT/'source-manifest.json').read_text(encoding='utf8'))
def originals():
    for item in original['files']:assert sha(ROOT/item['path'])==item['sha256'],item['path']
    for name in ['manifest.json','manifest-stage3.json','manifest-stage4.json','manifest-stage6.json','manifest-stage7.json']:
        prior=json.loads((ROOT/'rust/fixtures'/name).read_text(encoding='utf8'))
        for path,h in prior.get('sha256',{}).items():
            if path.startswith('rust/fixtures/'):assert sha(ROOT/path)==h,path
originals()
subprocess.run([sys.executable,str(ROOT/'.scratch/rust-headless/make_omni_trace.py')],cwd=ROOT,check=True)
runtime=json.loads((OUT/'runtime-checks.json').read_text(encoding='utf8'))
engine=Path(runtime['godot_path']);assert sha(engine)==runtime['godot_sha256']
runs=[]
for producer,fixture,label in [('rust_summary_oracle.gd','godot-summary-v2.json','summary'),('rust_summary_entry_oracle.gd','godot-entry-assessment-v1.json','entry')]:
    target=ROOT/'rust/fixtures'/fixture;before=sha(target)
    cmd=[str(engine),'--headless','--path',str(ROOT),'--log-file',str(OUT/f'stage8-{label}-engine.log'),'--script','res://tools/'+producer]
    result=subprocess.run(cmd,cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=60)
    text=result.stdout.decode('utf8',errors='replace')
    (OUT/f'stage8-godot-{label}.log').write_text(text.rstrip()+'\n',encoding='utf8',newline='\n')
    assert result.returncode==0 and 'SCRIPT ERROR' not in text and 'ERROR:' not in text,text
    assert sha(target)==before,fixture
    runs.append({'command':cmd,'exit_code':result.returncode})
originals()
data=json.loads((ROOT/'rust/fixtures/godot-summary-v2.json').read_text(encoding='utf8'))
asset=json.loads((ROOT/'assets/research/omni-event.json').read_text(encoding='utf8'))
paths=['rust/fixtures/godot-summary-v2.json','rust/fixtures/godot-entry-assessment-v1.json','assets/research/omni-event.json',
    'tools/rust_summary_oracle.gd','tools/rust_summary_entry_oracle.gd','.scratch/rust-headless/make_omni_trace.py','.scratch/rust-headless/omni_rows_trace.gd','.scratch/rust-headless/verify_summary.py',
    *['rust/crates/sim-core/src/'+name for name in ['summary.rs','summary_types.rs','omni.rs','integer.rs','entry_assessment.rs','lib.rs']],
    'rust/crates/sim-core/tests/experiment_summary.rs','rust/crates/sim-io/src/summary_oracle.rs','rust/crates/sim-io/src/omni_io.rs','rust/crates/sim-io/src/lib.rs','tools/Test-RustData.ps1','rust/Cargo.lock']
record={'schema':'solar-wind-summary-manifest/1','date':'2026-11-12','baseline_commit':'512f8519','original_files_unchanged':len(original['files']),
    'engine_version':runtime['version'],'engine_sha256':sha(engine),'runs':runs,'aggregation_cases':len(data['cases']),
    'omni_source_rows':len(asset['rows']),'omni_retained_rows':len(data['omni']['rows']),'omni_masked_rows':sum(not r.get('valid',False) for r in asset['rows']),
    'omni_apply_cases':len(data['omni']['applies']),'synthetic_omni_tables':len(data['omni']['tables']),'entry_assessment_cases':8,
    'normalization':'Aggregate/minimum output arrays are matched by complete typed condition identity; raw scalar fields, counts, status, eligibility, metric, and within-group accumulation use the original order/meaning. Minimum metric_key is the same label added by original export_results.',
    'filter_instrumentation':'Original _read_rows body; only function argument and IO loader statement replaced for synthetic quality cases.',
    'guard_contract':'Ambiguous/duplicate/excess seed plans, inexact floating integer identity and invalid SI/UTC are errors; masked null observations remain excluded without zero filling.',
    'sha256':{p:sha(ROOT/p) for p in paths}}
(ROOT/'rust/fixtures/manifest-stage8.json').write_text(json.dumps(record,ensure_ascii=False,indent=2)+'\n',encoding='utf8',newline='\n')
print(json.dumps({k:record[k] for k in ['aggregation_cases','omni_source_rows','omni_retained_rows','omni_masked_rows','omni_apply_cases','original_files_unchanged']}),flush=True)
