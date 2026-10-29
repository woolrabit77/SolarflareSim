$ErrorActionPreference = 'Stop'
$projectRoot = [System.IO.Path]::GetFullPath((Get-Location).Path)
$snapshot = [System.IO.Path]::GetFullPath((Join-Path $projectRoot '.scratch/shield-experiments/regression-snapshot'))
if (-not $snapshot.StartsWith($projectRoot + [System.IO.Path]::DirectorySeparatorChar, [System.StringComparison]::OrdinalIgnoreCase)) { throw 'Snapshot is outside the project.' }
if (Test-Path -LiteralPath $snapshot) { throw 'Snapshot already exists; preserve it and inspect the existing run.' }
foreach ($directory in @($snapshot, "$snapshot/docs", "$snapshot/native/bin", "$snapshot/.runtime/mhd-jobs", "$snapshot/.scratch/shield-experiments", "$snapshot/.scratch/shield-lab", "$snapshot/test-logs")) { New-Item -ItemType Directory -Path $directory -Force | Out-Null }
foreach ($directory in @('scripts','scenes','tests','assets','.godot')) { Copy-Item -LiteralPath "$projectRoot/$directory" -Destination "$snapshot/$directory" -Recurse }
Copy-Item -LiteralPath "$projectRoot/docs/validation" -Destination "$snapshot/docs/validation" -Recurse
foreach ($file in @('project.godot','export_presets.cfg','README.md','GLOSSARY.md')) { Copy-Item -LiteralPath "$projectRoot/$file" -Destination "$snapshot/$file" }
foreach ($file in @('solar_wind.gdextension','kernel_model.h','kernel_source.h','batch_kernel.h','accelerator.c')) { Copy-Item -LiteralPath "$projectRoot/native/$file" -Destination "$snapshot/native/$file" }
foreach ($file in @('solar_wind.dll','nvrtc64_120_0.dll','nvrtc-builtins64_129.dll')) { Copy-Item -LiteralPath "$projectRoot/native/bin/$file" -Destination "$snapshot/native/bin/$file" }
Copy-Item -LiteralPath "$projectRoot/native/mhd" -Destination "$snapshot/native/mhd" -Recurse
foreach ($name in @('earth-pulse-openmp-20261018','event-20230424-constant-20261019-r2')) { Copy-Item -LiteralPath "$projectRoot/.runtime/mhd-jobs/$name" -Destination "$snapshot/.runtime/mhd-jobs/$name" -Recurse }
foreach ($name in @('event-20230424-observed-20261019-r3','event-20230424-constant-20261019-r3')) {
    $destination = "$snapshot/.runtime/mhd-jobs/$name"
    New-Item -ItemType Directory -Path $destination -Force | Out-Null
    Copy-Item -LiteralPath "$projectRoot/.runtime/mhd-jobs/$name/PARAM.in" -Destination "$destination/PARAM.in"
}
Write-Output "REGRESSION SNAPSHOT READY: $snapshot"
