"""Replay the two independent Godot producers, preserve frozen inputs, record 07 evidence."""
from pathlib import Path
import hashlib,json,subprocess
ROOT=Path(__file__).resolve().parents[2]
OUT=ROOT/'docs/rust-headless/evidence'
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
original=json.loads((OUT/'source-manifest.json').read_text(encoding='utf8'))
def check_originals():
    for item in original['files']:assert sha(ROOT/item['path'])==item['sha256'],item['path']
    for name in ['manifest.json','manifest-stage3.json','manifest-stage4.json','manifest-stage6.json']:
        prior=json.loads((ROOT/'rust/fixtures'/name).read_text(encoding='utf8'))
        for path,digest in prior.get('sha256',{}).items():
            if path.startswith('rust/fixtures/'):assert sha(ROOT/path)==digest,path
check_originals()
runtime=json.loads((OUT/'runtime-checks.json').read_text(encoding='utf8'))
engine=Path(runtime['godot_path']);assert sha(engine)==runtime['godot_sha256']
commands=[]
for producer,fixture,label in [('rust_cell_oracle.gd','godot-cell-v3.json','cell'),('rust_cell_entry_oracle.gd','godot-cell-entry-v1.json','entry')]:
    path=ROOT/'rust/fixtures'/fixture;before=sha(path)
    cmd=[str(engine),'--headless','--path',str(ROOT),'--log-file',str(OUT/f'stage7-{label}-engine.log'),'--script','res://tools/'+producer]
    print(f'Replaying {producer}',flush=True)
    p=subprocess.run(cmd,cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=900)
    text=p.stdout.decode('utf8',errors='replace')
    (OUT/f'stage7-godot-{label}.log').write_text(text.rstrip()+'\n',encoding='utf8',newline='\n')
    assert p.returncode==0 and 'SCRIPT ERROR' not in text and 'ERROR:' not in text,text[-3000:]
    assert sha(path)==before,fixture
    commands.append({'command':cmd,'exit_code':p.returncode})
check_originals()
data=json.loads((ROOT/'rust/fixtures/godot-cell-v3.json').read_text(encoding='utf8'))
paths=['rust/fixtures/godot-cell-v3.json','rust/fixtures/godot-cell-entry-v1.json',
    'tools/rust_cell_oracle.gd','tools/rust_cell_entry_oracle.gd','.scratch/rust-headless/verify_cell.py',
    'rust/crates/sim-core/src/cell.rs','rust/crates/sim-core/src/cell_metrics.rs','rust/crates/sim-core/src/cell_shadow.rs',
    'rust/crates/sim-core/src/experiment.rs','rust/crates/sim-core/tests/shield_cell.rs','rust/crates/sim-io/src/cell_oracle.rs',
    'rust/crates/sim-core/src/lib.rs','rust/crates/sim-io/src/lib.rs','tools/Test-RustData.ps1','rust/Cargo.lock']
manifest={'schema':'solar-wind-cell-manifest/1','date':'2026-11-11','baseline_commit':'ae36593a','original_files_unchanged':len(original['files']),
    'engine_version':runtime['version'],'engine_sha256':sha(engine),'runs':commands,
    'cells':len(data['cells']),'retry_policies':len(data['retries']),'shadow_policies':len(data['shadows']),
    'trace_batches':len(data['traces']),'assessments':len(data['assessments']),'trace_candidates':sum(len(t['samples']) for t in data['traces']),
    'entry_summary_cases':3,'entry_reduction_cases':2,'latitude_boundary_events':24,
    'normalization':'Only host wall/profile time, backend label and additional Rust stop_reasons are removed. Scientific values, discrete status and ordered attempts/outcomes are compared. Rust progress metadata has a separate acceptance test.',
    'intermediate':'cell v1/v2 were extended with real pressure feedback, storm and physical/error/budget trace cases; v3 and cell-entry-v1 are immutable delivered inputs.',
    'sha256':{path:sha(ROOT/path) for path in paths}}
(ROOT/'rust/fixtures/manifest-stage7.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2)+'\n',encoding='utf8',newline='\n')
print(json.dumps({k:manifest[k] for k in ['cells','retry_policies','shadow_policies','trace_batches','assessments','trace_candidates','original_files_unchanged']}),flush=True)
