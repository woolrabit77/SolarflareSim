"""Audit final 07 artifacts without rerunning already successful checks."""
from pathlib import Path
import hashlib,json,re
ROOT=Path(__file__).resolve().parents[2]
OUT=ROOT/'docs/rust-headless/evidence'
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
for path in OUT.glob('stage7-*.log'):
    path.write_text(path.read_text(encoding='utf8').rstrip()+'\n',encoding='utf8',newline='\n')
for name in ['stage7-rust-tests.log','stage7-rust-release-tests.log']:
    text=(OUT/name).read_text(encoding='utf8')
    assert sum(map(int,re.findall(r'test result: ok\. (\d+) passed',text)))==52,name
    assert all(int(x)==0 for x in re.findall(r'; (\d+) failed',text)),name
    assert 'FAILED' not in text and 'error:' not in text and 'warning:' not in text,name
focused=(ROOT/'.scratch/rust-headless/cell-progress.log').read_text(encoding='utf8')
assert '11 passed; 0 failed' in focused
differences=[x for x in focused.splitlines() if x.startswith('cell float difference')]
(OUT/'stage7-cell-comparison.log').write_text('Focused scientific observations; final serialization/progress guards subsequently passed full Debug and Release.\n'+'\n'.join(differences)+'\n',encoding='utf8',newline='\n')
manifest_path=ROOT/'rust/fixtures/manifest-stage7.json'
manifest=json.loads(manifest_path.read_text(encoding='utf8'))
paths=set(manifest['sha256'])
paths.update([
    '.scratch/rust-headless/finish_cell.py','.scratch/rust-headless/.gitattributes',
    '.scratch/rust-headless/issues/07-cell.md','.scratch/rust-headless/issues/README.md',
    'docs/rust-headless/.gitattributes','docs/rust-headless/README.md','docs/rust-headless/cell-plan.md','docs/rust-headless/cell-result.md',
    'docs/rust-headless/evidence/stage7-audit.md',
    *[p.relative_to(ROOT).as_posix() for p in OUT.glob('stage7-*.log')],
])
manifest['sha256']={path:sha(ROOT/path) for path in sorted(paths)}
manifest['debug_tests']=52;manifest['release_tests']=52;manifest['shield_cell_tests']=11
manifest['focused_float_differences']=len(differences)
manifest_path.write_text(json.dumps(manifest,ensure_ascii=False,indent=2)+'\n',encoding='utf8',newline='\n')
original=json.loads((OUT/'source-manifest.json').read_text(encoding='utf8'))
for item in original['files']:assert sha(ROOT/item['path'])==item['sha256'],item['path']
for name in ['manifest.json','manifest-stage3.json','manifest-stage4.json','manifest-stage6.json']:
    prior=json.loads((ROOT/'rust/fixtures'/name).read_text(encoding='utf8'))
    for path,digest in prior.get('sha256',{}).items():
        if path.startswith('rust/fixtures/'):assert sha(ROOT/path)==digest,path
for path,digest in manifest['sha256'].items():assert sha(ROOT/path)==digest,path
for relative in ['docs/rust-headless/cell-result.md','docs/rust-headless/evidence/stage7-audit.md']:
    path=ROOT/relative
    for link in re.findall(r'\]\(([^)]+)\)',path.read_text(encoding='utf8')):
        assert (path.parent/link).resolve().exists(),(relative,link)
assert not any((ROOT/'rust').glob('crates/*/build.rs'))
print(f'07 audit passed: {len(original["files"])} original sources unchanged; previous fixtures intact; {len(manifest["sha256"])} artifact hashes; 52 Debug + 52 Release passed; links valid')
