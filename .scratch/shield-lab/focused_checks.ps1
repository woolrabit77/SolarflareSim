$ErrorActionPreference = 'Stop'
$taskRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$taskCopy = Join-Path $PSScriptRoot 'regression'
foreach ($taskFolder in @('scripts','tests')) { Copy-Item -LiteralPath (Join-Path $taskRoot $taskFolder) -Destination $taskCopy -Recurse -Force }
$env:APPDATA = Join-Path $PSScriptRoot 'profile\appdata'
$env:LOCALAPPDATA = Join-Path $PSScriptRoot 'profile\localdata'
$env:TEMP = Join-Path $PSScriptRoot 'profile\tmp'
$env:TMP = $env:TEMP
$taskGodot = 'C:\Users\woolr\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe'
$taskLogs = Join-Path $taskRoot 'docs\validation\shield-regression-20261026'
$taskResults = @()
foreach ($taskName in @('run_tests','native_acceleration_tests','particle_retirement_tests','shield_lab_ui_tests')) {
    $taskWatch = [Diagnostics.Stopwatch]::StartNew()
    $taskOutput = & $taskGodot --headless --path $taskCopy --log-file (Join-Path $taskLogs ($taskName + '-focused.engine.log')) --script ('res://tests/' + $taskName + '.gd') 2>&1
    $taskExit = $LASTEXITCODE
    $taskWatch.Stop()
    $taskOutput | Out-File -LiteralPath (Join-Path $taskLogs ($taskName + '-focused.log')) -Encoding utf8
    $taskText = $taskOutput -join "`n"
    $taskOk = $taskExit -eq 0 -and $taskText -notmatch '(?m)^(SCRIPT ERROR|ERROR:|FAIL:)|[1-9][0-9]* failed|leaked|still in use'
    $taskSummary = ([regex]::Matches($taskText,'[^\r\n]*passed,\s*\d+ failed[^\r\n]*') | ForEach-Object {$_.Value}) -join ' | '
    $taskRow = [PSCustomObject]@{test=$taskName + '.gd';passed=$taskOk;exit_code=$taskExit;wall_s=[Math]::Round($taskWatch.Elapsed.TotalSeconds,3);summary=$taskSummary}
    $taskResults += $taskRow
    Write-Output ($taskRow | ConvertTo-Json -Compress)
}
$taskResults | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $taskLogs 'focused-results.json') -Encoding utf8
if (@($taskResults | Where-Object {-not $_.passed}).Count -gt 0) { exit 1 }
