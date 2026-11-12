"""Fast bit-exact kernel regression test (a few seconds, no Godot needed).

Builds native/kernel_replay.c with the same compiler and float flags as the
DLL (tools/build-native.py) and replays the captured fixtures in native/fixtures.
  python tools/test-kernel.py [--bench N] [extra compiler flags via KERNEL_EXTRA_FLAGS]
Regenerate fixtures with tools/capture_kernel_fixtures.gd (golden = known-good DLL).
"""
import os, pathlib, subprocess, sys, tempfile
root = pathlib.Path(__file__).resolve().parents[1]
native = root / 'native'
compiler = root / '.runtime/toolchain/zig-windows-x86_64-0.13.0/zig.exe'
cache_root = pathlib.Path(os.environ.get('SOLAR_WIND_BUILD_CACHE', str(pathlib.Path(tempfile.gettempdir()) / 'solar-wind-shield-fidelity')))
env = os.environ.copy()
for key, folder in [('ZIG_GLOBAL_CACHE_DIR', 'zig-global'), ('ZIG_LOCAL_CACHE_DIR', 'zig-local'), ('TEMP', 'tmp'), ('TMP', 'tmp')]:
    target = cache_root / folder; target.mkdir(parents=True, exist_ok=True); env[key] = str(target)
out_dir = cache_root / 'kernel-replay'; out_dir.mkdir(parents=True, exist_ok=True)
exe = out_dir / 'kernel_replay.exe'
args = sys.argv[1:]
extra = os.environ.get('KERNEL_EXTRA_FLAGS', '').split()
cmd = [str(compiler), 'cc', '-O3', '-ffp-contract=off', '-fno-fast-math', *extra, '-target', 'x86_64-windows-gnu',
       str(native / 'kernel_replay.c'), '-o', str(exe), '-lkernel32']
subprocess.run(cmd, check=True, cwd=root, env=env)
fixtures = sorted(str(p) for p in (native / 'fixtures').iterdir() if p.is_dir())
sys.exit(subprocess.run([str(exe), *args, *fixtures], cwd=root, env=env).returncode)
