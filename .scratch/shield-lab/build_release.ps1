$ErrorActionPreference = 'Stop'
$taskRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$taskGodot = 'C:\Users\woolr\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe'
$taskTemplate = Join-Path ([Environment]::GetFolderPath('ApplicationData')) 'Godot\export_templates\4.7.2.stable\windows_release_x86_64.exe'
if (-not (Test-Path -LiteralPath $taskTemplate)) { throw 'Installed export template is missing.' }
$taskPreset = Join-Path $taskRoot 'export_presets.cfg'
$taskOriginal = [IO.File]::ReadAllText($taskPreset)
try {
    $taskCustom = $taskOriginal.Replace('custom_template/release=""', 'custom_template/release="' + $taskTemplate.Replace('\','/') + '"')
    [IO.File]::WriteAllText($taskPreset, $taskCustom, [Text.UTF8Encoding]::new($false))
    $env:APPDATA = Join-Path $PSScriptRoot 'profile\appdata'
    $env:LOCALAPPDATA = Join-Path $PSScriptRoot 'profile\localdata'
    $env:TEMP = Join-Path $PSScriptRoot 'profile\tmp'
    $env:TMP = $env:TEMP
    $taskLog = Join-Path $PSScriptRoot 'release-output.log'
    & $taskGodot --headless --path $taskRoot --log-file (Join-Path $PSScriptRoot 'release-engine.log') --export-release 'Windows Desktop' (Join-Path $taskRoot 'build\SolarWindLab.exe') *> $taskLog
    $taskExit = $LASTEXITCODE
    $taskText = Get-Content -LiteralPath $taskLog -Raw -Encoding utf8
    if ($taskExit -ne 0 -or $taskText -match '(?m)^(SCRIPT ERROR|ERROR:)|Export failed') { throw "Export failed: $taskLog" }
    Copy-Item -LiteralPath (Join-Path $taskRoot 'README.md') -Destination (Join-Path $taskRoot 'build') -Force
    Copy-Item -LiteralPath (Join-Path $taskRoot 'GLOSSARY.md') -Destination (Join-Path $taskRoot 'build') -Force
    Copy-Item -LiteralPath (Join-Path $taskRoot 'docs') -Destination (Join-Path $taskRoot 'build') -Recurse -Force
    Write-Output ('BUILT: ' + (Join-Path $taskRoot 'build\SolarWindLab.exe'))
} finally {
    [IO.File]::WriteAllText($taskPreset, $taskOriginal, [Text.UTF8Encoding]::new($false))
}
