"""Finalize evidence metadata without rerunning a successful simulation/test."""
from pathlib import Path
import hashlib,json,re
ROOT=Path(__file__).resolve().parents[2]
OUT=ROOT/'docs/rust-headless/evidence'
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
for path in OUT.glob('stage6-*.log'):
    path.write_text(path.read_text(encoding='utf8').rstrip()+'\n',encoding='utf8',newline='\n')
for name in ['stage6-rust-tests.log','stage6-rust-release-tests.log']:
    log=(OUT/name).read_text(encoding='utf8')
    assert sum(map(int,re.findall(r'test result: ok\. (\d+) passed',log)))==41,name
    assert 'FAILED' not in log and 'error:' not in log and 'warning:' not in log,name
    assert all(int(n)==0 for n in re.findall(r'; (\d+) failed',log)),name
focused=(ROOT/'.scratch/rust-headless/paired-progress.log').read_text(encoding='utf8')
assert '12 passed; 0 failed' in focused
observations=[line for line in focused.splitlines() if line.startswith(('paired float difference','Godot paired comparison:','Rust uninterrupted'))]
note='Focused observations before final stricter persistent-input/weight/momentum checks; final strict comparator passed both full Debug/Release suites.\n'
(OUT/'stage6-paired-comparison.log').write_text(note+'\n'.join(observations)+'\n',encoding='utf8',newline='\n')
record=json.loads((ROOT/'rust/fixtures/manifest-stage6.json').read_text(encoding='utf8'))
paths=set(record['sha256'])
paths.update([
    'docs/rust-headless/.gitattributes','.scratch/rust-headless/.gitattributes',
    'rust/crates/sim-core/Cargo.toml','rust/crates/sim-io/Cargo.toml',
    'rust/crates/sim-core/src/lib.rs','rust/crates/sim-io/src/lib.rs','tools/Test-RustData.ps1',
    'docs/rust-headless/paired-result.md','docs/rust-headless/evidence/stage6-audit.md',
    '.scratch/rust-headless/finish_paired.py','.scratch/rust-headless/issues/06-paired.md',
    '.scratch/rust-headless/issues/README.md','docs/rust-headless/README.md',
    *['docs/rust-headless/evidence/'+name for name in ['stage6-rust-tests.log','stage6-rust-release-tests.log','stage6-paired-comparison.log','stage6-godot-paired.log','stage6-core-dependencies.log']]
])
record['sha256']={path:sha(ROOT/path) for path in sorted(paths)}
record['final_debug_tests']=41;record['final_release_tests']=41;record['paired_tests']=12
(ROOT/'rust/fixtures/manifest-stage6.json').write_text(json.dumps(record,ensure_ascii=False,indent=2)+'\n',encoding='utf8',newline='\n')
old=json.loads((OUT/'source-manifest.json').read_text(encoding='utf8'))
for f in old['files']:assert sha(ROOT/f['path'])==f['sha256'],f['path']
for name in ['manifest.json','manifest-stage3.json','manifest-stage4.json']:
    manifest=json.loads((ROOT/'rust/fixtures'/name).read_text(encoding='utf8'))
    for path,h in manifest.get('sha256',{}).items():
        if path.startswith('rust/fixtures/'):assert sha(ROOT/path)==h,path
for path,h in record['sha256'].items():assert sha(ROOT/path)==h,path
for relative in ['docs/rust-headless/paired-result.md','docs/rust-headless/evidence/stage6-audit.md']:
    path=ROOT/relative
    for link in re.findall(r'\]\(([^)]+)\)',path.read_text(encoding='utf8')):
        assert (path.parent/link).resolve().exists(),(relative,link)
print('06 audit: 165 original sources unchanged; previous fixtures intact; final 41 Debug + 41 Release passed; evidence hashes and result links valid')
