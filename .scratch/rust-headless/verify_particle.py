"""Replay the original/instrumented Godot oracle and fingerprint the 04 deliverable."""
from pathlib import Path
import hashlib,json,subprocess,collections
ROOT=Path(__file__).resolve().parents[2]
OUT=ROOT/'docs/rust-headless/evidence'
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
old=json.loads((OUT/'source-manifest.json').read_text(encoding='utf8'))
for f in old['files']:assert sha(ROOT/f['path'])==f['sha256'],f['path']
stage3=json.loads((ROOT/'rust/fixtures/manifest-stage3.json').read_text(encoding='utf8'))
for name,h in stage3['sha256'].items():
    if name.startswith('rust/fixtures/'):assert sha(ROOT/name)==h,name
subprocess.run(['C:/Users/woolr/AppData/Local/Programs/Python/Python313/python.exe',str(ROOT/'.scratch/rust-headless/make_particle_trace.py')],cwd=ROOT,check=True)
version=json.loads((OUT/'runtime-checks.json').read_text(encoding='utf8'))
engine=Path(version['godot_path'])
assert sha(engine)==version['godot_sha256']
fixture=ROOT/'rust/fixtures/godot-particle-v5.json'
before=sha(fixture)
cmd=[str(engine),'--headless','--path',str(ROOT),'--log-file',str(OUT/'stage4-particle-engine.log'),'--script','res://tools/rust_particle_oracle.gd']
p=subprocess.run(cmd,cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=60)
text=p.stdout.decode('utf8',errors='replace')
(OUT/'stage4-godot-particle.log').write_text(text,encoding='utf8',newline='\n')
assert p.returncode==0 and 'SCRIPT ERROR' not in text,text[-1000:]
assert sha(fixture)==before
data=json.loads(fixture.read_text(encoding='utf8'))
events=collections.Counter(e['kind'] for c in data['cases'] for f in c['frames'] for e in f['events'])
paths=[fixture,ROOT/'tools/rust_particle_oracle.gd',ROOT/'.scratch/rust-headless/make_particle_trace.py',ROOT/'.scratch/rust-headless/particle_trace.gd',
       ROOT/'rust/crates/sim-core/src/particle.rs',ROOT/'rust/crates/sim-core/src/em.rs',ROOT/'rust/crates/sim-core/src/confined.rs',
       ROOT/'rust/crates/sim-core/tests/particle_oracle.rs',ROOT/'rust/crates/sim-io/src/particle_oracle.rs']
record={'schema':'solar-wind-particle-manifest/1','date':'2026-11-10','baseline_commit':'dea8ad71','original_files_unchanged':len(old['files']),
        'engine_version':version['version'],'engine_sha256':sha(engine),'command':cmd,'exit_code':p.returncode,
        'cases':len(data['cases']),'updates':sum(len(c['frames']) for c in data['cases']),'events':dict(events),
        'chosen_substeps':sum(len(f['substeps']) for c in data['cases'] for f in c['frames']),
        'residence_checks':len(data['residence']),'sha256':{p.relative_to(ROOT).as_posix():sha(p) for p in paths},
        'instrumentation':'same original source and inputs; ordered observations only; output and input immutability checked against uninstrumented engine',
        'domain_exit_annotation':'derived from terminal outside state excluding impacts; substep is the last executed zero-based index',
        'collision_tie_check':'exact equal fractions tested at first_impact; overlapping fixed bodies are rejected by normal config validation',
        'superseded':'v1 had shared config metadata; v2-v4 are intermediate corpora kept only in scratch; v5 is the delivered oracle'}
(ROOT/'rust/fixtures/manifest-stage4.json').write_text(json.dumps(record,ensure_ascii=False,indent=2)+'\n',encoding='utf8',newline='\n')
print(json.dumps({k:record[k] for k in ['cases','updates','events','chosen_substeps','residence_checks']}),flush=True)
