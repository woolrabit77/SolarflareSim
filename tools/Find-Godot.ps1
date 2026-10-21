param([string]$GodotPath = $env:GODOT_BIN)
$ErrorActionPreference = 'Stop'
if ($GodotPath -and (Test-Path -LiteralPath $GodotPath)) { return (Resolve-Path -LiteralPath $GodotPath).Path }
foreach ($name in @('godot4', 'godot')) {
    $found = Get-Command $name -ErrorAction SilentlyContinue
    if ($found) { return $found.Source }
}
$downloads = Join-Path $env:USERPROFILE 'Downloads'
$folders = Get-ChildItem -LiteralPath $downloads -Directory -Filter 'Godot_v*-stable_win64.exe' -ErrorAction SilentlyContinue | Sort-Object Name -Descending
foreach ($folder in $folders) {
    $found = Get-ChildItem -LiteralPath $folder.FullName -File -Filter '*_console.exe' | Select-Object -First 1
    if ($found) { return $found.FullName }
}
throw 'Godot 4 was not found. Set GODOT_BIN or pass -GodotPath with the executable path.'
