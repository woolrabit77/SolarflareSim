param()
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$package = Join-Path $root 'build'
$manifestPath = Join-Path $package 'package-manifest.json'
$manifest = if (Test-Path -LiteralPath $manifestPath) {
    Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json -AsHashtable
} else { @{ files = @{} } }
$newFiles = @(
    'SolarWindLab.exe','README.md','docs/VALIDATION.md','docs/CODE_REVIEW.md',
    'docs/EVENT_MHD_ACCURACY_20261019.md','docs/EVENT_MHD_IMPLEMENTATION_SPEC.md',
    'docs/EVENT_DRIVER_SOURCES_20261019.md','docs/MHD_WINDOWS_BUILD.md',
    'data/research/event-driver-20230424.json','data/research/event-driver-20230424.manifest.json',
    'data/research/event-mms1-trajectory.json','data/research/earth-event-20230424.in',
    'data/research/earth-event-20230424.json','data/research/event-observations-20230424.json',
    'data/research/event-constant-observer-20230424.json','data/research/event-comparison-20230424.json',
    'docs/validation/event-mhd-contract.json','docs/validation/event-driver-quality.json',
    'docs/validation/event-observer-match.json','docs/validation/event-review-regressions.json',
    'docs/validation/event-native-format.json','docs/validation/event-failure-state.json','docs/validation/event-position-precision.json','docs/validation/event-mhd-science.json',
    'docs/validation/event-render-results.json','docs/validation/event-mhd-first.png',
    'docs/validation/event-mhd-last.png','docs/validation/event-mhd-comparison.png',
    'docs/validation/event-comparison-panels.png',
    'docs/validation/mhd-line-visibility.json','docs/validation/mhd-magnetic-lines.png',
    'docs/validation/mhd-magnetic-lines-off.png','docs/validation/mhd-magnetic-lines-no-map.png',
    'docs/validation/particle-line-playback.json','docs/validation/particle-display-changes.json',
    'docs/validation/particle-line-pause.json','docs/validation/particle-lines-render.json',
    'docs/validation/particle-lines-64-running.png','docs/validation/particle-lines-24-running.png'
)
$allPaths = @($manifest.files.Keys) + $newFiles | Sort-Object -Unique
foreach ($relative in $allPaths) {
    $filePath = Join-Path $package $relative
    if (-not (Test-Path -LiteralPath $filePath -PathType Leaf)) { throw "Package file missing: $relative" }
    $file = Get-Item -LiteralPath $filePath
    $manifest.files[$relative] = @{
        bytes = $file.Length
        sha256 = (Get-FileHash -LiteralPath $filePath -Algorithm SHA256).Hash.ToLowerInvariant()
    }
}
$manifest['observed_event'] = Get-Content -LiteralPath (Join-Path $package 'docs/validation/event-mhd-science.json') -Raw | ConvertFrom-Json -AsHashtable
$manifest['event_capture'] = Get-Content -LiteralPath (Join-Path $package 'docs/validation/event-render-results.json') -Raw | ConvertFrom-Json -AsHashtable
$manifest['line_visibility'] = @{}
foreach ($scope in @('mhd-line-visibility','particle-line-playback','particle-display-changes','particle-line-pause','particle-lines-render')) {
    $manifest.line_visibility[$scope] = Get-Content -LiteralPath (Join-Path $package "docs/validation/$scope.json") -Raw | ConvertFrom-Json -AsHashtable
}
$manifest['event_validation_scopes'] = @{}
foreach ($scope in @('event-mhd-contract','event-driver-quality','event-observer-match','event-review-regressions','event-native-format','event-failure-state','event-position-precision')) {
    $manifest.event_validation_scopes[$scope] = Get-Content -LiteralPath (Join-Path $package "docs/validation/$scope.json") -Raw | ConvertFrom-Json -AsHashtable
}
$manifest['verification_policy'] = 'Each new scope stopped after its first clean success. Prior successful physics, CUDA, unified visualization and MHD suites were not rerun. New paired scientific calculations use new observed forcing and matched numerical settings.'
$manifest['inventory_updated_utc'] = [DateTime]::UtcNow.ToString('o')
[IO.File]::WriteAllText($manifestPath, ($manifest | ConvertTo-Json -Depth 50), [Text.UTF8Encoding]::new($false))
Write-Output "Updated package inventory: $($manifest.files.Count) files"
