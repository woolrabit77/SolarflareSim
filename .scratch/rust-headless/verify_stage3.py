"""Freeze provenance for the completed field/source port and replay legacy producers."""
from pathlib import Path
import hashlib,json,subprocess,time
ROOT=Path(__file__).resolve().parents[2]
OUT=ROOT/'docs/rust-headless/evidence'
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
old=json.loads((OUT/'source-manifest.json').read_text(encoding='utf8'))
for item in old['files']:
    assert sha(ROOT/item['path'])==item['sha256'],item['path']
engine_record=json.loads((OUT/'runtime-checks.json').read_text(encoding='utf8'))
engine=Path(engine_record['godot_path'])
assert sha(engine)==engine_record['godot_sha256']
scripts=[
 'tools/rust_oracle.gd','tools/rust_field_oracle.gd','tools/rust_field_extended_oracle.gd',
 'tools/rust_branch_field_oracle.gd','tools/rust_injection_oracle.gd',
 'tools/rust_injection_extended_oracle.gd','tools/rust_rng_edge_oracle.gd',
 'tests/shield_multistep_tests.gd'
]
checks=[]
for script in scripts:
    stem=Path(script).stem
    cmd=[str(engine),'--headless','--path',str(ROOT),'--log-file',str(OUT/f'stage3-{stem}-engine.log'),'--script','res://'+script]
    started=time.monotonic()
    p=subprocess.run(cmd,cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=60)
    text=p.stdout.decode('utf8',errors='replace')
    (OUT/f'stage3-{stem}.log').write_text(text,encoding='utf8')
    assert p.returncode==0 and 'SCRIPT ERROR' not in text,(script,text[-1000:])
    checks.append({'script':script,'command':cmd,'exit_code':p.returncode,'seconds':time.monotonic()-started,'log':f'stage3-{stem}.log'})
    print(script,'PASS',flush=True)
paths=[p for p in (ROOT/'rust/fixtures').glob('*.json') if not p.name.startswith('manifest')]
paths+=[ROOT/p for p in scripts if p.startswith('tools/')]
paths += [ROOT/'tools/rust_source_trace.gd',ROOT/'rust/Cargo.lock',ROOT/'assets/research/shield-curved-projector.json']
paths += list((ROOT/'rust/crates').rglob('*.rs'))+list((ROOT/'rust/crates').rglob('Cargo.toml'))
record={'schema':'solar-wind-field-source-manifest/1','date':'2026-11-10','reference_commit':old['head'],'original_files_unchanged':len(old['files']),'godot':engine_record['version'],'godot_executable_sha256':sha(engine),'godot_source_commit':'ed1daf0bf001b61586d9930840f2f1394092c079','target':'official Windows x86_64 standard-precision Godot, Rust Windows GNU CPU','checks':checks,'sha256':{p.relative_to(ROOT).as_posix():sha(p) for p in paths},'historical_stage2_manifest':'manifest.json stores the stage-2 Cargo.lock hash; this manifest records the current dev dependency lock'}
(ROOT/'rust/fixtures/manifest-stage3.json').write_text(json.dumps(record,ensure_ascii=False,indent=2)+'\n',encoding='utf8')
sources=[json.loads((ROOT/'rust/fixtures'/name).read_text()) for name in ['godot-injection64-v1.json','godot-injection-extended-v1.json']]
initial=sum(len(c['initial']) for dataset in sources for c in dataset)
attempts=sum(len(f['draws']) for dataset in sources for c in dataset for f in c['frames'])
rejected=sum(not d['accepted'] for dataset in sources for c in dataset for f in c['frames'] for d in f['draws'])
print(json.dumps({'initial_candidates':initial,'step_candidates':attempts,'rejected_step_candidates':rejected,'generation_steps':768,'original_source_hashes':len(old['files'])}))
