$ErrorActionPreference = 'Stop'
$root = [System.IO.Path]::GetFullPath((Get-Location).Path)
$snapshot = [System.IO.Path]::GetFullPath((Join-Path $root '.scratch/shield-experiments/release-snapshot'))
$output = [System.IO.Path]::GetFullPath((Join-Path $root 'build/ShieldExperiments-20261029'))
foreach ($path in @($snapshot, $output)) {
    if (-not $path.StartsWith($root + [System.IO.Path]::DirectorySeparatorChar, [System.StringComparison]::OrdinalIgnoreCase)) { throw 'Output path is outside the project.' }
    if (Test-Path -LiteralPath $path) { throw "Output already exists; preserve it: $path" }
}
$template = 'C:\Users\woolr\AppData\Roaming\Godot\export_templates\4.7.2.stable\windows_release_x86_64.exe'
$godot = 'C:\Users\woolr\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe'
if (-not (Test-Path -LiteralPath $template)) { throw 'Windows export template is missing.' }
foreach ($path in @($snapshot, $output, "$snapshot/native/bin", "$snapshot/native", "$snapshot/test-env/app", "$snapshot/test-env/local", "$snapshot/test-env/tmp")) { New-Item -ItemType Directory -Path $path -Force | Out-Null }
foreach ($directory in @('scripts','scenes','assets','.godot')) { Copy-Item -LiteralPath "$root/$directory" -Destination "$snapshot/$directory" -Recurse }
foreach ($file in @('project.godot','README.md','GLOSSARY.md')) { Copy-Item -LiteralPath "$root/$file" -Destination "$snapshot/$file" }
foreach ($file in @('solar_wind.gdextension','kernel_model.h','kernel_source.h','batch_kernel.h','accelerator.c')) { Copy-Item -LiteralPath "$root/native/$file" -Destination "$snapshot/native/$file" }
foreach ($file in @('solar_wind.dll','nvrtc64_120_0.dll','nvrtc-builtins64_129.dll')) { Copy-Item -LiteralPath "$root/native/bin/$file" -Destination "$snapshot/native/bin/$file" }
$preset = [System.IO.File]::ReadAllText("$root/export_presets.cfg")
$preset = $preset.Replace('custom_template/release=""', 'custom_template/release="' + $template.Replace('\','/') + '"')
[System.IO.File]::WriteAllText("$snapshot/export_presets.cfg", $preset, [System.Text.UTF8Encoding]::new($false))
$env:APPDATA = Join-Path $snapshot 'test-env/app'
$env:LOCALAPPDATA = Join-Path $snapshot 'test-env/local'
$env:TEMP = Join-Path $snapshot 'test-env/tmp'
$env:TMP = $env:TEMP
$logPath = Join-Path $snapshot 'export-output.log'
$messages = & $godot --headless --path $snapshot --log-file (Join-Path $snapshot 'export-engine.log') --export-release 'Windows Desktop' (Join-Path $output 'SolarWindLab.exe') 2>&1
$code = $LASTEXITCODE
$messages | Out-File -LiteralPath $logPath -Encoding utf8
if ($code -ne 0 -or @($messages | Where-Object { $_ -match 'SCRIPT ERROR|ERROR:|Export failed' }).Count -gt 0) { $messages | Select-Object -Last 35 | Write-Output; throw "Export failed. See $logPath" }
foreach ($folder in @('licenses','mhd','data')) { Copy-Item -LiteralPath "$root/build/$folder" -Destination "$output/$folder" -Recurse }
Copy-Item -LiteralPath "$root/docs" -Destination "$output/docs" -Recurse
foreach ($file in @('README.md','GLOSSARY.md')) { Copy-Item -LiteralPath "$root/$file" -Destination "$output/$file" }
if (Test-Path -LiteralPath "$root/build/실측-비교-보고서.html") { Copy-Item -LiteralPath "$root/build/실측-비교-보고서.html" -Destination "$output/실측-비교-보고서.html" }
Write-Output "ISOLATED RELEASE CREATED: $output"
