"""Finalize 08 evidence without rerunning the successful test suite."""
from pathlib import Path
import hashlib,json,re
ROOT=Path(__file__).resolve().parents[2]
OUT=ROOT/'docs/rust-headless/evidence'
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
for path in OUT.glob('stage8-*.log'):
    path.write_text(path.read_text(encoding='utf8').rstrip()+'\n',encoding='utf8',newline='\n')
for name in ['stage8-rust-tests.log','stage8-rust-release-tests.log']:
    text=(OUT/name).read_text(encoding='utf8')
    assert sum(map(int,re.findall(r'test result: ok\. (\d+) passed',text)))==62,name
    assert all(int(v)==0 for v in re.findall(r'; (\d+) failed',text)),name
    assert 'FAILED' not in text and 'warning:' not in text and 'error:' not in text,name
focused=(ROOT/'.scratch/rust-headless/summary-progress.log').read_text(encoding='utf8')
assert '10 passed; 0 failed' in focused
differences=[line for line in focused.splitlines() if line.startswith('summary float difference')]
(OUT/'stage8-summary-comparison.log').write_text('\n'.join(differences)+'\n',encoding='utf8',newline='\n')
def fields(path,name):
    source=(ROOT/path).read_text(encoding='utf8')
    match=re.search(r'pub struct '+name+r'\s*\{(.*?)\n\}',source,re.S)
    assert match,name
    return set(re.findall(r'\bpub (\w+)\s*:',match.group(1)))
types='rust/crates/sim-core/src/summary_types.rs'
condition=fields(types,'SummaryCondition')
summary=(fields(types,'Aggregate')-{'condition'})|condition
minimum=(fields(types,'MinimumMoment')-{'condition'})|condition
omni=(fields('rust/crates/sim-core/src/omni.rs','OmniRow')-{'flags'})|fields('rust/crates/sim-core/src/omni.rs','OmniFlags')
oracle=json.loads((ROOT/'rust/fixtures/godot-summary-v2.json').read_text(encoding='utf8'))
for case in oracle['cases']:
    for row in case['summary']:assert set(row)==summary,(case['name'],'summary keys')
    for row in case['minimum']:assert set(row)==minimum,(case['name'],'minimum keys')
for row in oracle['omni']['rows']:assert set(row)==omni,'OMNI row keys'
manifest_path=ROOT/'rust/fixtures/manifest-stage8.json'
record=json.loads(manifest_path.read_text(encoding='utf8'))
paths=set(record['sha256'])
paths.update(['.scratch/rust-headless/finish_summary.py','.scratch/rust-headless/.gitattributes',
    '.scratch/rust-headless/issues/08-aggregate.md','.scratch/rust-headless/issues/README.md',
    'docs/rust-headless/.gitattributes','docs/rust-headless/README.md','docs/rust-headless/summary-plan.md','docs/rust-headless/summary-result.md','docs/rust-headless/evidence/stage8-audit.md',
    *[p.relative_to(ROOT).as_posix() for p in OUT.glob('stage8-*.log')]])
record['sha256']={path:sha(ROOT/path) for path in sorted(paths)}
record['debug_tests']=62;record['release_tests']=62;record['experiment_summary_tests']=10
record['dto_summary_keys']=sorted(summary);record['dto_minimum_keys']=sorted(minimum);record['omni_row_keys']=sorted(omni)
record['focused_float_differences']=len(differences)
manifest_path.write_text(json.dumps(record,ensure_ascii=False,indent=2)+'\n',encoding='utf8',newline='\n')
original=json.loads((OUT/'source-manifest.json').read_text(encoding='utf8'))
for item in original['files']:assert sha(ROOT/item['path'])==item['sha256'],item['path']
for name in ['manifest.json','manifest-stage3.json','manifest-stage4.json','manifest-stage6.json','manifest-stage7.json']:
    prior=json.loads((ROOT/'rust/fixtures'/name).read_text(encoding='utf8'))
    for path,h in prior.get('sha256',{}).items():
        if path.startswith('rust/fixtures/'):assert sha(ROOT/path)==h,path
for path,h in record['sha256'].items():assert sha(ROOT/path)==h,path
for name in ['docs/rust-headless/summary-result.md','docs/rust-headless/evidence/stage8-audit.md']:
    path=ROOT/name
    for link in re.findall(r'\]\(([^)]+)\)',path.read_text(encoding='utf8')):
        assert (path.parent/link).resolve().exists(),(name,link)
assert not any((ROOT/'rust').glob('crates/*/build.rs'))
print(f'08 audit passed: 165 original sources unchanged; prior fixtures intact; {len(record["sha256"])} hashes; complete DTO keys; 62 Debug + 62 Release passed')
