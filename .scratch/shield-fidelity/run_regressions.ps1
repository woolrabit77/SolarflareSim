$ErrorActionPreference = 'Stop'
$taskRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$taskCopy = Join-Path $PSScriptRoot 'regression'
New-Item -ItemType Directory -Path $taskCopy -Force | Out-Null
foreach ($taskFolder in @('scripts','scenes','assets','native','docs','.godot')) {
    Copy-Item -LiteralPath (Join-Path $taskRoot $taskFolder) -Destination $taskCopy -Recurse -Force
}
Copy-Item -LiteralPath (Join-Path $taskRoot 'tests') -Destination $taskCopy -Recurse -Force
Copy-Item -LiteralPath (Join-Path $taskRoot 'project.godot') -Destination $taskCopy -Force
Copy-Item -LiteralPath (Join-Path $taskRoot 'README.md') -Destination $taskCopy -Force
New-Item -ItemType Directory -Path (Join-Path $taskCopy '.runtime'),(Join-Path $taskCopy '.scratch\shield-lab') -Force | Out-Null
Copy-Item -LiteralPath (Join-Path $taskRoot '.runtime\mhd-jobs') -Destination (Join-Path $taskCopy '.runtime') -Recurse -Force
$taskLogs = Join-Path $taskRoot 'docs\validation\shield-fidelity-regression-20261026'
New-Item -ItemType Directory -Path $taskLogs -Force | Out-Null
$env:APPDATA = Join-Path $PSScriptRoot 'profile\appdata'
$env:LOCALAPPDATA = Join-Path $PSScriptRoot 'profile\localdata'
$env:TEMP = Join-Path $PSScriptRoot 'profile\tmp'
$env:TMP = $env:TEMP
$taskGodot = 'C:\Users\woolr\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe'
$taskResults = @()
$taskTests = Get-ChildItem -LiteralPath (Join-Path $taskCopy 'tests') -Filter '*.gd' | Sort-Object @{Expression={if ($_.Name -eq 'shield_lab_tests.gd') {0} elseif ($_.Name -eq 'run_tests.gd') {1} else {2}}},Name
foreach ($taskTest in $taskTests) {
    $taskName = $taskTest.BaseName
    $taskOut = Join-Path $taskLogs ($taskName + '.log')
    $taskErr = Join-Path $taskLogs ($taskName + '.stderr.log')
    $taskArgs = @('--headless','--path',('"' + $taskCopy + '"'),'--log-file',('"' + (Join-Path $taskLogs ($taskName + '.engine.log')) + '"'),'--script',('res://tests/' + $taskTest.Name))
    $taskWatch = [Diagnostics.Stopwatch]::StartNew()
    $taskProcess = Start-Process -FilePath $taskGodot -ArgumentList $taskArgs -WindowStyle Hidden -PassThru -RedirectStandardOutput $taskOut -RedirectStandardError $taskErr
    $taskTimeout = -not $taskProcess.WaitForExit(120000)
    if ($taskTimeout) { $taskProcess.Kill(); $taskProcess.WaitForExit() }
    $taskWatch.Stop()
    $taskText = (Get-Content -LiteralPath $taskOut -Raw -Encoding utf8) + (Get-Content -LiteralPath $taskErr -Raw -Encoding utf8)
    $taskSummaries = [regex]::Matches($taskText,'[^\r\n]*(?:passed,\s*\d+ failed|SKIPPED:)[^\r\n]*') | ForEach-Object {$_.Value}
    $taskBad = $taskText -match '(?m)^(SCRIPT ERROR|ERROR:|FAIL:)|[1-9][0-9]* failed|leaked|still in use'
    $taskOk = -not $taskTimeout -and $taskProcess.ExitCode -eq 0 -and -not $taskBad
    $taskRow = [PSCustomObject]@{test=$taskTest.Name;passed=$taskOk;exit_code=$taskProcess.ExitCode;timeout=$taskTimeout;wall_s=[Math]::Round($taskWatch.Elapsed.TotalSeconds,3);summary=($taskSummaries -join ' | ')}
    $taskResults += $taskRow
    $taskResults | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $taskLogs 'results.json') -Encoding utf8
    Write-Output ($taskRow | ConvertTo-Json -Compress)
}
$taskFailures = @($taskResults | Where-Object {-not $_.passed})
Write-Output ('FULL REGRESSION: {0} scripts passed, {1} failed' -f ($taskResults.Count - $taskFailures.Count),$taskFailures.Count)
if ($taskFailures.Count -gt 0) { exit 1 }
