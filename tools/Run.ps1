param([string]$GodotPath)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$godot = & (Join-Path $PSScriptRoot 'Find-Godot.ps1') -GodotPath $GodotPath
& $godot --path $root
exit $LASTEXITCODE
