$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$saved = @{}
foreach ($key in @('APPDATA','LOCALAPPDATA','TEMP','TMP')) { $saved[$key] = [Environment]::GetEnvironmentVariable($key,'Process') }
try {
    $env:APPDATA = Join-Path $root '.runtime/appdata'
    $env:LOCALAPPDATA = Join-Path $root '.runtime/localdata'
    $env:TEMP = Join-Path $root '.runtime/tmp'
    $env:TMP = $env:TEMP
    $capture = Join-Path $root 'docs/validation/research-observations.png'
    $log = Join-Path $root 'docs/validation/observation-quality-render.log'
    $captureArgs = @('--position','-20000,-20000','--log-file',('"' + $log + '"'),'--','--capture-ui','--capture-observations',('"--capture-path=' + $capture + '"'))
    $process = Start-Process -FilePath (Join-Path $root 'build/SolarWindLab.exe') -ArgumentList $captureArgs -WindowStyle Hidden -PassThru
    if (-not $process.WaitForExit(60000)) { $process.Kill(); throw 'Observation capture timed out.' }
    if ($process.ExitCode -ne 0 -or -not (Test-Path -LiteralPath $capture)) { throw 'Observation capture failed.' }
    if ((Get-Content -LiteralPath $log -Raw) -match 'SCRIPT ERROR|ERROR:|leaked|still in use') { throw 'Observation capture logged an error.' }
    Write-Output 'SUCCESS. Stop: only the discovered observation-quality display was captured.'
} finally {
    foreach ($key in $saved.Keys) { [Environment]::SetEnvironmentVariable($key,$saved[$key],'Process') }
}
