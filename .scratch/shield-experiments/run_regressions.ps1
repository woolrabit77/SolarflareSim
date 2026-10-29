$ErrorActionPreference = 'Stop'
$projectRoot = [System.IO.Path]::GetFullPath((Get-Location).Path)
$snapshot = [System.IO.Path]::GetFullPath((Join-Path $projectRoot '.scratch/shield-experiments/regression-snapshot'))
if (-not $snapshot.StartsWith($projectRoot + [System.IO.Path]::DirectorySeparatorChar, [System.StringComparison]::OrdinalIgnoreCase)) { throw 'Snapshot is outside the project.' }
if (-not (Test-Path -LiteralPath (Join-Path $snapshot 'project.godot'))) { throw 'Prepare the isolated regression snapshot first.' }
$godot = 'C:\Users\woolr\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe'
$envFolder = Join-Path $snapshot 'test-env'
foreach ($name in @('app','local','tmp')) { New-Item -ItemType Directory -Path (Join-Path $envFolder $name) -Force | Out-Null }
$env:APPDATA = Join-Path $envFolder 'app'
$env:LOCALAPPDATA = Join-Path $envFolder 'local'
$env:TEMP = Join-Path $envFolder 'tmp'
$env:TMP = $env:TEMP
$logFolder = Join-Path $snapshot 'test-logs'
$summaryPath = Join-Path $logFolder 'summary.json'
if (Test-Path -LiteralPath $summaryPath) { throw 'Regression results already exist; preserve them rather than overwrite.' }
$skip = @('coupled_render_capture.gd','mhd_completed_capture.gd')
$results = [System.Collections.Generic.List[object]]::new()
$files = Get-ChildItem -LiteralPath (Join-Path $snapshot 'tests') -Filter '*.gd' -File | Sort-Object Name
foreach ($test in $files) {
    if ($test.Name -in $skip) {
        $results.Add(@{name=$test.Name; status='headless-render-skip'; exit_code=$null; seconds=0; diagnostics=@()})
        Write-Output "SKIP $($test.Name): render capture requires a display"
        continue
    }
    $output = Join-Path $logFolder ($test.BaseName + '.out')
    $errors = Join-Path $logFolder ($test.BaseName + '.err')
    $arguments = '--headless --path "{0}" --script "res://tests/{1}"' -f $snapshot, $test.Name
    $timer = [System.Diagnostics.Stopwatch]::StartNew()
    $process = Start-Process -FilePath $godot -ArgumentList $arguments -WindowStyle Hidden -PassThru -RedirectStandardOutput $output -RedirectStandardError $errors
    $timeoutMs = if ($test.Name -eq 'mhd_completed_output.gd') { 600000 } else { 240000 }
    $timedOut = -not $process.WaitForExit($timeoutMs)
    if ($timedOut) { $process.Kill(); $process.WaitForExit() }
    $timer.Stop()
    $content = @()
    if (Test-Path -LiteralPath $output) { $content += Get-Content -LiteralPath $output -Encoding UTF8 }
    if (Test-Path -LiteralPath $errors) { $content += Get-Content -LiteralPath $errors -Encoding UTF8 }
    $diagnostics = @($content | Where-Object { $_ -match 'FAIL:|SCRIPT ERROR|Failed to load script' } | Select-Object -First 12)
    $status = if ($timedOut) { 'timeout' } elseif ($process.ExitCode -ne 0 -or $diagnostics.Count -gt 0) { 'failed' } else { 'passed' }
    $results.Add(@{name=$test.Name; status=$status; exit_code=$process.ExitCode; seconds=$timer.Elapsed.TotalSeconds; diagnostics=$diagnostics})
    Write-Output ('{0} {1} ({2:N1}s)' -f $status.ToUpperInvariant(), $test.Name, $timer.Elapsed.TotalSeconds)
    @{status='running'; results=@($results.ToArray())} | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath (Join-Path $logFolder 'progress.json') -Encoding UTF8
}
$report = @{status='complete'; completed_at=[DateTimeOffset]::Now.ToString('o'); tests=@($results.ToArray()); passed=@($results | Where-Object status -eq 'passed').Count; failed=@($results | Where-Object status -eq 'failed').Count; timeouts=@($results | Where-Object status -eq 'timeout').Count; skipped=@($results | Where-Object status -eq 'headless-render-skip').Count; scope='All tests/*.gd, except the two display-only capture scripts. Isolated copy; actual MHD source outputs copied read-only from the prior run and all writes stay in this copy.'}
$report | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath $summaryPath -Encoding UTF8
Write-Output ('REGRESSION COMPLETE: {0} passed, {1} failed, {2} timeout, {3} skipped' -f $report.passed,$report.failed,$report.timeouts,$report.skipped)
if ($report.failed -gt 0 -or $report.timeouts -gt 0) { exit 1 }
