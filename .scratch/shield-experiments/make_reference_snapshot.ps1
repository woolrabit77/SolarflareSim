param([Parameter(Mandatory = $true)][string]$Name)
$ErrorActionPreference = 'Stop'
if ($Name -notmatch '^reference-(snapshot|smoke-[a-zA-Z0-9-]+)$') { throw 'Unexpected snapshot name.' }
$projectRoot = [System.IO.Path]::GetFullPath((Get-Location).Path)
$snapshot = [System.IO.Path]::GetFullPath((Join-Path $projectRoot ".scratch/shield-experiments/$Name"))
if (-not $snapshot.StartsWith($projectRoot + [System.IO.Path]::DirectorySeparatorChar, [System.StringComparison]::OrdinalIgnoreCase)) { throw 'Snapshot is outside the project.' }
if (Test-Path -LiteralPath $snapshot) { throw 'Snapshot already exists; preserve it and resume.' }
foreach ($folder in @($snapshot, "$snapshot/.godot", "$snapshot/native/bin", "$snapshot/assets", "$snapshot/docs/validation/shield-experiments", "$snapshot/.scratch/shield-experiments")) { New-Item -ItemType Directory -Path $folder -Force | Out-Null }
Copy-Item -LiteralPath "$projectRoot/scripts" -Destination "$snapshot/scripts" -Recurse
Copy-Item -LiteralPath "$projectRoot/assets/research" -Destination "$snapshot/assets/research" -Recurse
Copy-Item -LiteralPath "$projectRoot/project.godot" -Destination "$snapshot/project.godot"
foreach ($name in @('kernel_model.h', 'kernel_source.h', 'batch_kernel.h', 'accelerator.c')) { Copy-Item -LiteralPath "$projectRoot/native/$name" -Destination "$snapshot/native/$name" }
Copy-Item -LiteralPath "$projectRoot/native/bin/solar_wind.dll" -Destination "$snapshot/native/bin/solar_wind.dll"
Copy-Item -LiteralPath "$projectRoot/.scratch/shield-experiments/reference_worker.gd" -Destination "$snapshot/.scratch/shield-experiments/reference_worker.gd"
Copy-Item -LiteralPath "$projectRoot/docs/validation/shield-experiments/reference-schedule.json" -Destination "$snapshot/docs/validation/shield-experiments/reference-schedule.json"
Set-Content -LiteralPath "$snapshot/.godot/extension_list.cfg" -Encoding UTF8 -Value 'res://native/solar_wind.gdextension'
@'
[configuration]
entry_symbol = "solar_wind_init"
compatibility_minimum = "4.4"
reloadable = false

[libraries]
windows.debug.x86_64 = "res://native/bin/solar_wind.dll"
windows.release.x86_64 = "res://native/bin/solar_wind.dll"
'@ | Set-Content -LiteralPath "$snapshot/native/solar_wind.gdextension" -Encoding UTF8
Write-Output $snapshot
