import json,pathlib,subprocess,os,tempfile
root=pathlib.Path(__file__).resolve().parents[1]
native=root/'native'
(native/'kernel_source.h').write_text('static const char kernel_source[]=\n'+json.dumps((native/'kernel_model.h').read_text())+';\n')
compiler=root/'.runtime/toolchain/zig-windows-x86_64-0.13.0/zig.exe'
env=os.environ.copy()
cache_root=pathlib.Path(os.environ.get('SOLAR_WIND_BUILD_CACHE',str(pathlib.Path(tempfile.gettempdir())/'solar-wind-shield-fidelity')))
for key,folder in [('ZIG_GLOBAL_CACHE_DIR','zig-global'),('ZIG_LOCAL_CACHE_DIR','zig-local'),('TEMP','tmp'),('TMP','tmp')]:
    target=cache_root/folder;target.mkdir(parents=True,exist_ok=True);env[key]=str(target)
subprocess.run([str(compiler),'cc','-O3','-ffp-contract=off','-fno-fast-math','-shared','-target','x86_64-windows-gnu',str(native/'accelerator.c'),'-o',str(native/'bin/solar_wind.dll'),'-lkernel32'],check=True,cwd=root,env=env)
print('Native Float64/CUDA bridge built.')
