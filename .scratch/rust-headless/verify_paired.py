"""Replay the immutable Godot paired oracle and record the ticket 06 evidence."""
from pathlib import Path
import hashlib,json,subprocess
ROOT=Path(__file__).resolve().parents[2]
OUT=ROOT/'docs/rust-headless/evidence'
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
old=json.loads((OUT/'source-manifest.json').read_text(encoding='utf8'))
for f in old['files']:assert sha(ROOT/f['path'])==f['sha256'],f['path']
for name in ['manifest.json','manifest-stage3.json','manifest-stage4.json']:
    manifest=json.loads((ROOT/'rust/fixtures'/name).read_text(encoding='utf8'))
    for path,h in manifest.get('sha256',{}).items():
        if path.startswith('rust/fixtures/'):assert sha(ROOT/path)==h,path
runtime=json.loads((OUT/'runtime-checks.json').read_text(encoding='utf8'))
engine=Path(runtime['godot_path'])
assert sha(engine)==runtime['godot_sha256']
fixture=ROOT/'rust/fixtures/godot-paired-v2.json'
before=sha(fixture)
command=[str(engine),'--headless','--path',str(ROOT),'--log-file','res://.scratch/rust-headless/paired-engine.log','--script','res://tools/rust_paired_oracle.gd']
p=subprocess.run(command,cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=60)
log=p.stdout.decode('utf8',errors='replace')
(OUT/'stage6-godot-paired.log').write_text(log,encoding='utf8',newline='\n')
assert p.returncode==0 and 'SCRIPT ERROR' not in log,log
assert sha(fixture)==before
data=json.loads(fixture.read_text(encoding='utf8'))
paths=[fixture,ROOT/'tools/rust_paired_oracle.gd',Path(__file__),
    *[ROOT/'rust/crates/sim-core/src'/name for name in ['paired.rs','fields.rs','injection.rs','particle.rs','projector.rs','validate.rs']],
    ROOT/'rust/crates/sim-core/tests/paired_restart.rs',ROOT/'rust/crates/sim-io/src/run_checkpoint.rs',ROOT/'rust/crates/sim-io/src/paired_oracle.rs',
    ROOT/'rust/Cargo.lock']
record={'schema':'solar-wind-paired-manifest/1','date':'2026-11-11','baseline_commit':'41bd703',
    'original_files_unchanged':len(old['files']),'engine_version':runtime['version'],'engine_sha256':sha(engine),
    'command':command,'exit_code':p.returncode,'cases':len(data['cases']),'action_frames':sum(len(c['frames']) for c in data['cases']),
    'godot_restart_exact':data['godot_restart_exact'],'sha256':{p.relative_to(ROOT).as_posix():sha(p) for p in paths},
    'normalization':'Only compute_backend_actual labels are normalized for Godot/Rust scientific comparison. Rust rollback and restart compare raw complete envelopes including CPU provenance and projector.',
    'intermediate':'v1 scratch corpus was extended with charged divergent branches and residence expiry; immutable v2 is the delivered oracle'}
(ROOT/'rust/fixtures/manifest-stage6.json').write_text(json.dumps(record,ensure_ascii=False,indent=2)+'\n',encoding='utf8',newline='\n')
print(json.dumps({k:record[k] for k in ['cases','action_frames','original_files_unchanged','godot_restart_exact']}))
