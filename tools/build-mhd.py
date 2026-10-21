"""Rebuild the pinned Windows MHD adapter with an existing portable toolchain.

The source archives are staged under .runtime/solvers/BATSRUS. Use the pinned
repository URLs in docs/MHD_WINDOWS_BUILD.md to obtain them. This script never
installs a system compiler, changes the physics, or runs scientific validation.
An existing ASCII junction to that source tree avoids GNU make's path limits.
"""
from pathlib import Path
import argparse
import hashlib
import json
import os
import re
import shutil
import subprocess

ROOT = Path(__file__).resolve().parents[1]
PINS = {
    'BATSRUS': '18794b493c1a39654fe7c7c7a068b5340b17be0a',
    'share': '31b0f9beea135274b4efd76a349db3159bf8dd3f',
    'util': 'b7a24a6cc31a4f860f48da0d85c9485967c1aa6a',
    'srcBATL': '389779b1f1afd9414fea0dbbe6b5e47751e0db34',
}
SCATTER = '''
! Windows serial adapter: genuine one-rank copy, no invented MPI-IO success.
subroutine MPI_SCATTER(sendbuf,sendcount,sendtype,&
                      recvbuf,recvcount,recvtype,root,comm,ierror)
  integer, intent(in) :: sendcount,sendtype,recvcount,recvtype,root,comm
  integer, intent(out):: ierror
  character (LEN=*)   :: sendbuf,recvbuf
  call MPI_SIMPLE_COPY('MPI_SCATTER',sendbuf,sendcount,sendtype,&
       recvbuf,recvcount,recvtype)
  ierror=0
end subroutine MPI_SCATTER

subroutine MPI_FILE_CLOSE(fh,ierror)
  integer, intent(inout) :: fh
  integer, intent(out) :: ierror
  ierror=1
  error stop 'MPI_FILE_CLOSE: MPI-IO unavailable; use serial idl_ascii output'
end subroutine MPI_FILE_CLOSE
'''


def edit(path, operation):
    old = path.read_text(encoding='utf-8')
    new = operation(old)
    if new != old:
        path.write_text(new, encoding='utf-8')


def adapt_source(source):
    config = source / 'share/Scripts/Config.pl'
    edit(config, lambda s: s if '$OS="Linux" if $OS =~ /MINGW' in s else
         s.replace('chop $OS;', 'chop $OS;\n$OS="Linux" if $OS =~ /MINGW|MSYS|Windows_NT/i;', 1))
    utility = source / 'share/Library/src/ModUtility_c.c'
    edit(utility, lambda s: s if '#include <direct.h>' in s else
         s.replace('#include <sys/stat.h>', '#include <sys/stat.h>\n#ifdef _WIN32\n#include <direct.h>\n#endif')
         .replace('int retval = mkdir(path, perm);', '#ifdef _WIN32\n  int retval = _mkdir(path);\n#else\n  int retval = mkdir(path, perm);\n#endif'))
    serial = source / 'util/NOMPI/src/NOMPI.f90'
    edit(serial, lambda s: s if 'subroutine MPI_SCATTER(' in s else s + SCATTER)


def configure_files(source):
    edit(source / 'Makefile.def', lambda s: s.replace('/c/Users/', 'C:/Users/'))
    conf = source / 'Makefile.conf'
    def flags(s):
        s = re.sub(r'^LINK\.f90\s*=.*$', 'LINK.f90 = ${CUSTOMPATH_F}gfortran', s, flags=re.M)
        s = re.sub(r'^MPILIB\s*=.*$', 'MPILIB = -L${LIBDIR} -lNOMPI', s, flags=re.M)
        s = re.sub(r'^COMPILE\.mpicxx\s*=.*$', 'COMPILE.mpicxx = g++', s, flags=re.M)
        s = re.sub(r'^COMPILE\.mpicc\s*=.*$', 'COMPILE.mpicc = gcc', s, flags=re.M)
        s = re.sub(r'^#?OPENMPFLAG\s*=.*$', 'OPENMPFLAG = -fopenmp', s, flags=re.M)
        if '-D_USE_MATH_DEFINES' not in s:
            s = re.sub(r'^(FLAGCC\s*=)', r'\1 -D_USE_MATH_DEFINES ', s, flags=re.M)
        return s
    edit(conf, flags)
    rules = source / 'share/Library/src/Makefile.RULES'
    edit(rules, lambda s: s.replace('mpif90', '${COMPILE.f90}'))
    shutil.copyfile(source / 'src/ModOptimizeParam_orig.f90', source / 'src/ModOptimizeParam.f90')


def record_provenance(destination):
    hashes = {}
    for name in ['BATSRUS.exe', 'PostIDL.exe', 'mhd_launcher.exe']:
        hashes[name] = hashlib.sha256((destination / name).read_bytes()).hexdigest()
    data = {'source_pins': PINS, 'toolchain': 'w64devkit x64 2.10.1',
            'toolchain_archive_sha256': 'add1edf984ce4d473cfeb7c52e0ab38db73a855bba6c7f564d5e16648eb2896a',
            'mode': '3D Mhd / Default / NOMPI / OpenMP / double / 10,10,10 / ng=2',
            'physics_adaptations': 'None. Runtime ModOptimizeParam restored, not input-specialized.',
            'os_adapters': ['MinGW OS recognition', '_mkdir signature', 'ASCII make path',
                            'serial compiler/link settings', '_USE_MATH_DEFINES',
                            'missing single-rank MPI_SCATTER copy and fail-fast unsupported MPI_FILE_CLOSE'],
            'sha256': hashes, 'source_url': 'https://github.com/SWMFsoftware/BATSRUS/tree/' + PINS['BATSRUS']}
    (destination / 'provenance.json').write_text(json.dumps(data, indent=2), encoding='utf-8')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--ascii-source', type=Path, help='Existing ASCII junction to .runtime/solvers/BATSRUS')
    parser.add_argument('--ascii-toolchain', type=Path, help='Existing ASCII junction to .runtime/toolchain/w64devkit')
    parser.add_argument('--record-only', action='store_true', help='Record already built binaries; do not rebuild or rerun validation')
    args = parser.parse_args()
    destination = ROOT / 'native/mhd'
    destination.mkdir(parents=True, exist_ok=True)
    if args.record_only:
        record_provenance(destination)
        return
    if not args.ascii_source or not args.ascii_toolchain:
        parser.error('Both existing ASCII junctions are required for a rebuild')
    source = args.ascii_source.absolute()
    toolchain = args.ascii_toolchain.absolute()
    for value in [str(source), str(toolchain)]:
        if not value.isascii() or ' ' in value:
            parser.error('GNU make aliases must be ASCII paths without spaces')
    if source.resolve() != (ROOT / '.runtime/solvers/BATSRUS').resolve():
        parser.error('Source junction must resolve to this workspace runtime source')
    if toolchain.resolve() != (ROOT / '.runtime/toolchain/w64devkit').resolve():
        parser.error('Toolchain junction must resolve to this workspace runtime toolchain')
    # Official make removes Tmp_ while linking; validate its resolved target.
    if not (source / 'src/Tmp_').resolve().is_relative_to(source.resolve()):
        parser.error('Unsafe temporary build path')
    env = os.environ.copy()
    env['PATH'] = 'C:/Program Files/Git/usr/bin;' + str(toolchain / 'bin') + ';' + env['PATH']
    env['MSYS'] = 'winsymlinks:native'
    env['LC_ALL'] = 'C'
    bash = ['C:/Program Files/Git/bin/bash.exe', '--noprofile', '--norc', '-c']
    adapt_source(source)
    subprocess.run(bash + ['perl Config.pl -install -compiler=gfortran -nompi'], cwd=source, env=env, check=True)
    configure_files(source)
    subprocess.run(bash + ['perl Config.pl -nompi -e=Mhd -u=Default -ng=2 -g=10,10,10 -openmp'], cwd=source, env=env, check=True)
    configure_files(source)
    subprocess.run(bash + ['make NOMPI GITINFO=NO && make BATSRUS PIDL GITINFO=NO -j4'], cwd=source, env=env, check=True)
    for name in ['BATSRUS.exe', 'PostIDL.exe']:
        shutil.copyfile(source / 'src' / name, destination / name)
    subprocess.run([str(toolchain / 'bin/gcc.exe'), str(ROOT / 'native/mhd_launcher.c'), '-O2', '-municode', '-static',
                    '-o', str(destination / 'mhd_launcher.exe')], check=True)
    record_provenance(destination)


if __name__ == '__main__':
    main()
