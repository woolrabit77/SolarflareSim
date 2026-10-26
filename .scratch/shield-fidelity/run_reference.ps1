$ErrorActionPreference='Stop'
$taskRoot=(Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
Set-Location -LiteralPath $taskRoot
$env:APPDATA=Join-Path $PSScriptRoot 'reference-profile\appdata'
$env:LOCALAPPDATA=Join-Path $PSScriptRoot 'reference-profile\localdata'
$env:TEMP=Join-Path $PSScriptRoot 'reference-profile\tmp'; $env:TMP=$env:TEMP
New-Item -ItemType Directory -Path $env:APPDATA,$env:LOCALAPPDATA,$env:TEMP -Force | Out-Null
$taskGodot='C:\Users\woolr\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe'
& $taskGodot --headless --path $taskRoot --log-file (Join-Path $PSScriptRoot 'reference-engine.log') --script 'res://scripts/shield/reference_run.gd' -- --use-plan *> (Join-Path $PSScriptRoot 'reference-output.log')
$taskExit=$LASTEXITCODE
& $taskGodot --headless --path $taskRoot --log-file (Join-Path $PSScriptRoot 'reference-analysis-engine.log') --script 'res://scripts/shield/reference_report.gd' *> (Join-Path $PSScriptRoot 'reference-analysis-output.log')
& 'C:\Users\woolr\.cache\codex-runtimes\codex-primary-runtime\dependencies\python\python.exe' -X utf8 (Join-Path $PSScriptRoot 'render_reference.py')
Write-Output ('REFERENCE EXIT: '+$taskExit)
exit $taskExit
