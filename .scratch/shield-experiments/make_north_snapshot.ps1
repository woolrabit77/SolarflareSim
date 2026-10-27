$ErrorActionPreference = 'Stop'
$projectRoot = [System.IO.Path]::GetFullPath((Get-Location).Path)
$snapshot = [System.IO.Path]::GetFullPath((Join-Path $projectRoot '.scratch/shield-experiments/north-snapshot'))
if (-not $snapshot.StartsWith($projectRoot + [System.IO.Path]::DirectorySeparatorChar, [System.StringComparison]::OrdinalIgnoreCase)) {
    throw 'Snapshot path is outside the project.'
}
if (Test-Path -LiteralPath $snapshot) { throw 'Snapshot already exists; preserve it and resume instead.' }
foreach ($folder in @($snapshot, "$snapshot/.godot", "$snapshot/native/bin", "$snapshot/assets/research", "$snapshot/docs/validation/shield-experiments", "$snapshot/.scratch/shield-experiments")) {
    New-Item -ItemType Directory -Path $folder -Force | Out-Null
}
Copy-Item -LiteralPath "$projectRoot/scripts" -Destination "$snapshot/scripts" -Recurse
Copy-Item -LiteralPath "$projectRoot/project.godot" -Destination "$snapshot/project.godot"
Copy-Item -LiteralPath "$projectRoot/native/kernel_model.h" -Destination "$snapshot/native/kernel_model.h"
Copy-Item -LiteralPath "$projectRoot/native/bin/solar_wind.dll" -Destination "$snapshot/native/bin/solar_wind.dll"
Copy-Item -LiteralPath "$projectRoot/assets/research/shield-curved-projector.json" -Destination "$snapshot/assets/research/shield-curved-projector.json"
Copy-Item -LiteralPath "$projectRoot/docs/validation/shield-experiments/entry-comparison.json" -Destination "$snapshot/docs/validation/shield-experiments/entry-comparison.json"
Copy-Item -LiteralPath "$projectRoot/.scratch/shield-experiments/north_bulk.gd" -Destination "$snapshot/.scratch/shield-experiments/north_bulk.gd"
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
Write-Output "CPU-only snapshot created: $snapshot"
