"""Workspace-local build dependencies for the native kernel (nothing is installed system-wide).

  python tools/prepare-native-deps.py              download + verify zig 0.13.0 into .runtime/toolchain
  python tools/prepare-native-deps.py --nvrtc      also fetch the optional NVRTC DLLs into native/bin
  python tools/prepare-native-deps.py --check      verify what is already present, download nothing

solar_wind.dll is tracked in the repository, so none of this is needed to RUN the app. It is
needed to rebuild the DLL (tools/build-native.py) or run the kernel replay test (tools/test-kernel.py).
Downloads are checked against the SHA-256 values pinned below; a mismatch aborts.
"""
import hashlib, json, pathlib, sys, urllib.request, zipfile

ROOT = pathlib.Path(__file__).resolve().parents[1]
DEST = ROOT / '.runtime' / 'toolchain'

ZIG_VERSION = '0.13.0'
ZIG_URL = 'https://ziglang.org/download/0.13.0/zig-windows-x86_64-0.13.0.zip'
ZIG_SHA256 = 'd859994725ef9402381e557c60bb57497215682e355204d754ee3df75ee3c158'
ZIG_DIR = DEST / 'zig-windows-x86_64-0.13.0'

NVRTC_PACKAGE = 'nvidia-cuda-nvrtc-cu12'
NVRTC_VERSION = '12.9.86'
NVRTC_WHEEL_SHA256 = '72972ebdcf504d69462d3bcd67e7b81edd25d0fb85a2c46d3ea3517666636349'
NVRTC_DLLS = ['nvrtc64_120_0.dll', 'nvrtc-builtins64_129.dll']


def get(url):
    with urllib.request.urlopen(url, timeout=120) as r:
        return r.read()


def sha256(data):
    return hashlib.sha256(data).hexdigest()


def zig(check_only):
    exe = ZIG_DIR / 'zig.exe'
    if exe.exists():
        print('zig %s: present (%s)' % (ZIG_VERSION, exe))
        return True
    if check_only:
        print('zig %s: MISSING (run without --check to download)' % ZIG_VERSION)
        return False
    DEST.mkdir(parents=True, exist_ok=True)
    print('downloading', ZIG_URL, flush=True)
    data = get(ZIG_URL)
    if sha256(data) != ZIG_SHA256:
        raise SystemExit('zig checksum mismatch: expected %s, got %s' % (ZIG_SHA256, sha256(data)))
    archive = DEST / 'zig.zip'
    archive.write_bytes(data)
    with zipfile.ZipFile(archive) as z:
        z.extractall(DEST)
    print('zig %s: ready' % ZIG_VERSION, flush=True)
    return exe.exists()


def nvrtc(check_only):
    folder = ROOT / 'native' / 'bin'
    present = all((folder / n).exists() for n in NVRTC_DLLS)
    if present:
        print('NVRTC: present (%s)' % ', '.join(NVRTC_DLLS))
        return True
    if check_only:
        print('NVRTC: MISSING (optional; only the CUDA path uses it)')
        return True
    meta = json.loads(get('https://pypi.org/pypi/%s/%s/json' % (NVRTC_PACKAGE, NVRTC_VERSION)))
    wheel = next(v for v in meta['urls'] if v['filename'].endswith('win_amd64.whl'))
    if wheel['digests']['sha256'] != NVRTC_WHEEL_SHA256:
        raise SystemExit('NVRTC wheel digest changed on PyPI: %s' % wheel['digests']['sha256'])
    data = get(wheel['url'])
    if sha256(data) != NVRTC_WHEEL_SHA256:
        raise SystemExit('NVRTC checksum mismatch')
    DEST.mkdir(parents=True, exist_ok=True)
    (DEST / wheel['filename']).write_bytes(data)
    folder.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(DEST / wheel['filename']) as z:
        for member in z.namelist():
            if (member.endswith('.dll') and '.alt.' not in member) or 'LICENSE' in member:
                (folder / pathlib.PurePosixPath(member).name).write_bytes(z.read(member))
    (folder / 'nvrtc-provenance.json').write_text(json.dumps({'url': wheel['url'], 'sha256': NVRTC_WHEEL_SHA256, 'version': NVRTC_VERSION}, indent=2))
    print('NVRTC: ready', flush=True)
    return True


def main(argv):
    check_only = '--check' in argv
    ok = zig(check_only)
    if '--nvrtc' in argv or check_only:
        ok = nvrtc(check_only) and ok
    sys.exit(0 if ok else 1)


if __name__ == '__main__':
    main(sys.argv[1:])
