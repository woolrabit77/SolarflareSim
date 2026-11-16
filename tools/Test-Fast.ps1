param([string]$GodotPath)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$godot = & (Join-Path $PSScriptRoot 'Find-Godot.ps1') -GodotPath $GodotPath
$failed = $false
function Run-Step([string]$name, [scriptblock]$command) {
    Write-Output "== $name"
    $started = Get-Date
    # Native tools print progress to stderr; under 'Stop' that would abort the whole script.
    $ErrorActionPreference = 'Continue'
    $output = & $command 2>&1 | ForEach-Object { "$_" }
    $exitCode = $LASTEXITCODE
    $output | Write-Output
    $bad = @($output | Where-Object { $_ -cmatch 'SCRIPT ERROR|ERROR:|FAIL' })
    Write-Output ("-- {0}: exit {1}, {2:N1} s" -f $name, $exitCode, ((Get-Date) - $started).TotalSeconds)
    if ($exitCode -ne 0 -or $bad.Count -gt 0) { $script:failed = $true; Write-Output "FAILED: $name" }
}
Run-Step 'parse check' { & $godot --headless --path $root --quit }
Run-Step 'fast_tests' { & $godot --headless --path $root --script res://tests/fast_tests.gd }
Run-Step 'lab_smoke' { & $godot --headless --path $root --script res://tests/lab_smoke.gd }
if (Test-Path (Join-Path $PSScriptRoot 'test-kernel.py')) {
    Run-Step 'kernel replay' { & python (Join-Path $PSScriptRoot 'test-kernel.py') }
}
Run-Step 'version consistency' { & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'Check-Version.ps1') }
if ((Test-Path (Join-Path $PSScriptRoot 'build-docs.py')) -and (Test-Path (Join-Path $root 'docs\manual.md'))) {
    Run-Step 'docs html' { & python -I (Join-Path $PSScriptRoot 'build-docs.py') (Join-Path ([IO.Path]::GetTempPath()) 'solar-wind-docs-check') }
}
if ($failed) { throw 'Fast tests failed.' }
Write-Output 'Fast tests passed.'
