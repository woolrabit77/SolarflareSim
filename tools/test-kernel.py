"""Fast bit-exact kernel regression test (a few seconds, no Godot needed).

Builds native/kernel_replay.c with the same compiler and float flags as the
DLL (tools/build-native.py) and replays the captured fixtures in native/fixtures.
  python tools/test-kernel.py [--bench N] [--stats] [--threads N] [extra compiler flags via KERNEL_EXTRA_FLAGS]
Without --threads the replay runs twice: single-threaded and with the default worker pool
(SOLAR_WIND_THREADS or logical CPUs - 1, max 8); both must match the goldens bit for bit.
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
runs = [args] if '--threads' in args else [['--threads', '1', *args], args]
code = 0
for run_args in runs:
    label = 'threads ' + (run_args[run_args.index('--threads') + 1] if '--threads' in run_args else 'default')
    print('== replay,', label)
    sys.stdout.flush()
    code = subprocess.run([str(exe), *run_args, *fixtures], cwd=root, env=env).returncode or code
sys.exit(code)
