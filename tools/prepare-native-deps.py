"""Workspace-local compiler/NVRTC setup. Scientific data: import_research_data.py."""
import concurrent.futures, hashlib, json, pathlib, urllib.request, zipfile
ROOT=pathlib.Path(__file__).resolve().parents[1]
DEST=ROOT/'.runtime'/'toolchain'
DEST.mkdir(parents=True,exist_ok=True)

def get(url):
    with urllib.request.urlopen(url,timeout=90) as r: return r.read()

def zig():
    info=json.loads(get('https://ziglang.org/download/index.json'))['0.13.0']['x86_64-windows']
    archive=DEST/'zig.zip'
    if not (DEST/'zig-windows-x86_64-0.13.0'/'zig.exe').exists():
        data=get(info['tarball'])
        assert hashlib.sha256(data).hexdigest()==info['shasum'],'Zig checksum mismatch'
        archive.write_bytes(data)
        with zipfile.ZipFile(archive) as z:z.extractall(DEST)
    print('Compiler ready',flush=True)

def nvrtc():
    info=json.loads(get('https://pypi.org/pypi/nvidia-cuda-nvrtc-cu12/12.9.86/json'))
    wheel=next(v for v in info['urls'] if v['filename'].endswith('win_amd64.whl'))
    folder=ROOT/'native'/'bin'
    folder.mkdir(parents=True,exist_ok=True)
    if not (folder/'nvrtc64_120_0.dll').exists():
        data=get(wheel['url'])
        assert hashlib.sha256(data).hexdigest()==wheel['digests']['sha256'],'NVRTC checksum mismatch'
        archive=DEST/wheel['filename'];archive.write_bytes(data)
        with zipfile.ZipFile(archive) as z:
            for member in z.namelist():
                if (member.endswith('.dll') and '.alt.' not in member) or 'LICENSE' in member:
                    (folder/pathlib.PurePosixPath(member).name).write_bytes(z.read(member))
        (folder/'nvrtc-provenance.json').write_text(json.dumps({'url':wheel['url'],'sha256':wheel['digests']['sha256'],'version':info['info']['version']},indent=2))
    print('NVRTC ready',flush=True)

with concurrent.futures.ThreadPoolExecutor(max_workers=3) as pool:
    for result in concurrent.futures.as_completed([pool.submit(f) for f in [zig,nvrtc]]):
        try: result.result()
        except Exception as error:print(type(error).__name__,str(error),flush=True)
