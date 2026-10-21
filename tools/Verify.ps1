param([string]$GodotPath, [switch]$SkipRenderedCapture, [switch]$RenderedOnly, [switch]$CheckUi, [switch]$CaptureSun, [switch]$SolarOnly, [switch]$ContinuousOnly, [switch]$ContinuousRegressions, [switch]$WorkerLifecycle, [switch]$ParticleGate, [switch]$FlowOnly, [switch]$FlowRegressions, [switch]$FlowDetails, [switch]$PrecisionOnly)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$godot = & (Join-Path $PSScriptRoot 'Find-Godot.ps1') -GodotPath $GodotPath
$runtime = Join-Path $root '.runtime'
$validation = Join-Path $root 'docs\validation'
New-Item -ItemType Directory -Path $runtime,$validation -Force | Out-Null
$savedAppdata = $env:APPDATA
$savedLocal = $env:LOCALAPPDATA
$savedTemp = $env:TEMP
$savedTmp = $env:TMP
try {
    $env:APPDATA = Join-Path $runtime 'appdata'
    $env:LOCALAPPDATA = Join-Path $runtime 'localdata'
    $env:TEMP = Join-Path $runtime 'tmp'
    $env:TMP = $env:TEMP
    New-Item -ItemType Directory -Path $env:APPDATA,$env:LOCALAPPDATA,$env:TEMP -Force | Out-Null
    if (-not $RenderedOnly) {
        $testScript = if ($PrecisionOnly) { 'res://tests/precision_ui_tests.gd' } elseif ($FlowDetails) { 'res://tests/flow_detail_tests.gd' } elseif ($FlowRegressions) { 'res://tests/flow_regression_tests.gd' } elseif ($FlowOnly) { 'res://tests/flow_view_tests.gd' } elseif ($ParticleGate) { 'res://tests/particle_gate_tests.gd' } elseif ($WorkerLifecycle) { 'res://tests/worker_lifecycle_tests.gd' } elseif ($ContinuousRegressions) { 'res://tests/continuous_regressions.gd' } elseif ($ContinuousOnly) { 'res://tests/continuous_view_tests.gd' } elseif ($SolarOnly) { 'res://tests/solar_source_tests.gd' } else { 'res://tests/run_tests.gd' }
        $testLog = if ($PrecisionOnly) { 'precision-ui-output.log' } elseif ($FlowDetails) { 'flow-detail-output.log' } elseif ($FlowRegressions) { 'flow-regression-output.log' } elseif ($FlowOnly) { 'flow-view-output.log' } elseif ($ParticleGate) { 'particle-gate-output.log' } elseif ($WorkerLifecycle) { 'worker-lifecycle-output.log' } elseif ($ContinuousRegressions) { 'continuous-regression-output.log' } elseif ($ContinuousOnly) { 'continuous-test-output.log' } elseif ($SolarOnly) { 'solar-source-test-output.log' } else { 'test-output.log' }
        $output = & $godot --headless --path $root --log-file (Join-Path $runtime 'tests-engine.log') --script $testScript 2>&1
        $exitCode = $LASTEXITCODE
        $output | Out-File -LiteralPath (Join-Path $validation $testLog) -Encoding utf8
        $output | Write-Output
        if ($exitCode -ne 0 -or ($output -match 'SCRIPT ERROR|ERROR:|FAIL:|leaked|still in use').Count -gt 0 -or -not ($output -match 'VERIFICATION: .*0 failed')) { throw "Automated suite failed; inspect docs/validation/$testLog." }
    }
    # 2026-10-21: --capture-flow was retired with the GPU wind-line view (wind_paths.gd);
    # -FlowOnly now runs only the trimmed headless flow_view_tests. Headless runs use the
    # dummy renderer, so tests skip PNG captures there (environment limit, not a failure).
    if ($FlowOnly -and -not $SkipRenderedCapture) { throw 'The -FlowOnly rendered capture is retired; rerun with -SkipRenderedCapture.' }
    if (-not $SkipRenderedCapture) {
        $exe = Join-Path $root 'build\SolarWindLab.exe'
        if (-not (Test-Path -LiteralPath $exe)) { throw 'Build the Windows executable first, or use -SkipRenderedCapture.' }
        $capture = Join-Path $validation $(if ($PrecisionOnly) { 'precision-main.png' } elseif ($FlowOnly) { 'flow-view.png' } elseif ($ContinuousOnly) { 'continuous-view.png' } else { 'interface.png' })
        $captureLog = Join-Path $validation 'executable-engine.log'
        $launchArgs = @('--position','-20000,-20000','--log-file',('"' + $captureLog + '"'),'--','--capture-ui',('"--capture-path=' + $capture + '"'))
        if ($CheckUi) { $launchArgs += '--check-ui' }
        if ($CaptureSun) { $launchArgs += '--capture-sun' }
        if ($ContinuousOnly) { $launchArgs += '--capture-continuous' }
        if ($FlowOnly) { $launchArgs += '--capture-flow' }
        if ($PrecisionOnly) { $launchArgs += '--capture-precision' }
        $process = Start-Process -FilePath $exe -ArgumentList $launchArgs -WindowStyle Hidden -PassThru
        if (-not $process.WaitForExit(120000)) { $process.Kill(); throw 'Rendered executable capture timed out.' }
        if ($process.ExitCode -ne 0 -or -not (Test-Path -LiteralPath $capture)) { throw 'Rendered executable capture failed.' }
        $captureOutput = Get-Content -LiteralPath $captureLog -Raw -Encoding UTF8
        if ($captureOutput -match 'SCRIPT ERROR|ERROR:|leaked|still in use') { throw 'Executable logged an error; inspect executable-engine.log.' }
    }
    Write-Output 'SUCCESS. Stop here; repeat only after a newly discovered problem or a failure fix.'
} finally {
    $env:APPDATA = $savedAppdata
    $env:LOCALAPPDATA = $savedLocal
    $env:TEMP = $savedTemp
    $env:TMP = $savedTmp
}
