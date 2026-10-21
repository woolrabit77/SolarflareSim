param([string]$GodotPath)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$godot = & (Join-Path $PSScriptRoot 'Find-Godot.ps1') -GodotPath $GodotPath
$version = (& $godot --version).Trim()
$versionFolder = ($version -split '\.official')[0]
$template = Join-Path $env:APPDATA "Godot\export_templates\$versionFolder\windows_release_x86_64.exe"
if (-not (Test-Path -LiteralPath $template)) { throw "Install the $versionFolder Windows export templates in Godot first." }
$runtime = Join-Path $root '.runtime'
$build = Join-Path $root 'build'
New-Item -ItemType Directory -Path $runtime,$build -Force | Out-Null
$presetPath = Join-Path $root 'export_presets.cfg'
$original = [IO.File]::ReadAllText($presetPath)
$custom = $original.Replace('custom_template/release=""', 'custom_template/release="' + $template.Replace('\','/') + '"')
$savedAppdata = $env:APPDATA
$savedLocal = $env:LOCALAPPDATA
$savedTemp = $env:TEMP
$savedTmp = $env:TMP
try {
    [IO.File]::WriteAllText($presetPath, $custom, [Text.UTF8Encoding]::new($false))
    $env:APPDATA = Join-Path $runtime 'appdata'
    $env:LOCALAPPDATA = Join-Path $runtime 'localdata'
    $env:TEMP = Join-Path $runtime 'tmp'
    $env:TMP = $env:TEMP
    New-Item -ItemType Directory -Path $env:APPDATA,$env:LOCALAPPDATA,$env:TEMP -Force | Out-Null
    $output = & $godot --headless --path $root --log-file (Join-Path $runtime 'build.log') --export-release 'Windows Desktop' (Join-Path $build 'SolarWindLab.exe') 2>&1
    $exitCode = $LASTEXITCODE
    $output | Out-File -LiteralPath (Join-Path $runtime 'build-output.log') -Encoding utf8
    $output | Write-Output
    if ($exitCode -ne 0 -or ($output -match 'SCRIPT ERROR|ERROR:|Export failed').Count -gt 0) { throw 'Export failed. See .runtime/build-output.log.' }
    Copy-Item -LiteralPath (Join-Path $root 'docs') -Destination $build -Recurse -Force
    Copy-Item -LiteralPath (Join-Path $root 'README.md') -Destination $build -Force
    # Godot exports GDExtension libraries/dependencies beside the executable.
    $licenseDir = Join-Path $build 'licenses'
    New-Item -ItemType Directory -Path $licenseDir -Force | Out-Null
    Copy-Item -LiteralPath (Join-Path $root 'assets\fonts\OFL.txt') -Destination (Join-Path $licenseDir 'OFL-NotoSansKR.txt') -Force
    Copy-Item -LiteralPath (Join-Path $root 'native\bin\License.txt') -Destination (Join-Path $licenseDir 'NVIDIA-NVRTC-License.txt') -Force
    Copy-Item -LiteralPath (Join-Path $root 'native\THIRD_PARTY_NOTICES.txt') -Destination $licenseDir -Force
    Copy-Item -LiteralPath (Join-Path $root '.runtime\toolchain\zig-windows-x86_64-0.13.0\lib\libc\mingw\COPYING') -Destination (Join-Path $licenseDir 'MinGW-COPYING.txt') -Force
    foreach ($notice in @('Apache-2.0.txt','SWMF-data-LICENSE.txt')) {
        Copy-Item -LiteralPath (Join-Path $root ('native\licenses\' + $notice)) -Destination $licenseDir -Force
    }
    $mhdDestination = Join-Path $build 'mhd'
    New-Item -ItemType Directory -Path $mhdDestination -Force | Out-Null
    foreach ($program in @('mhd_launcher.exe','BATSRUS.exe','PostIDL.exe')) {
        Copy-Item -LiteralPath (Join-Path $root ('native\mhd\' + $program)) -Destination $mhdDestination -Force
    }
    Copy-Item -LiteralPath (Join-Path $root '.runtime\toolchain\w64devkit\COPYING.MinGW-w64-runtime.txt') -Destination (Join-Path $licenseDir 'MHD-MinGW-runtime.txt') -Force
    foreach ($repo in @('BATSRUS','BATSRUS\share','BATSRUS\util','BATSRUS\srcBATL')) {
        $licenseName = 'MHD-' + ($repo.Replace('\','-')) + '-LICENSE.txt'
        Copy-Item -LiteralPath (Join-Path $root ('.runtime\solvers\' + $repo + '\LICENSE.txt')) -Destination (Join-Path $licenseDir $licenseName) -Force
    }
    Copy-Item -LiteralPath (Join-Path $root 'native\mhd\provenance.json') -Destination $mhdDestination -Force
    $researchDestination = Join-Path $build 'data\research'
    New-Item -ItemType Directory -Path $researchDestination -Force | Out-Null
    foreach ($dataset in @('omni-event.json','mhd-case.json','example-observer-track.json','matched-20230424.json','mhd-20230424.json','mms1-20230424-track.json','earth-pressure-pulse.json','earth-pressure-pulse.in','event-driver-20230424.json','event-driver-20230424.manifest.json','event-mms1-trajectory.json','earth-event-20230424.in','earth-event-20230424.json','event-observations-20230424.json','event-constant-observer-20230424.json','event-comparison-20230424.json')) {
        Copy-Item -LiteralPath (Join-Path $root ('assets\research\' + $dataset)) -Destination $researchDestination -Force
    }
    Copy-Item -LiteralPath (Join-Path $root 'GLOSSARY.md') -Destination $build -Force
    $comparisonReport = Join-Path $root 'reports\fidelity-20261017\.data-app-offline\exports\fidelity-report.html'
    if (Test-Path -LiteralPath $comparisonReport) {
        Copy-Item -LiteralPath $comparisonReport -Destination (Join-Path $build '실측-비교-보고서.html') -Force
    }
    Write-Output "Built: $(Join-Path $build 'SolarWindLab.exe')"
} finally {
    [IO.File]::WriteAllText($presetPath, $original, [Text.UTF8Encoding]::new($false))
    $env:APPDATA = $savedAppdata
    $env:LOCALAPPDATA = $savedLocal
    $env:TEMP = $savedTemp
    $env:TMP = $savedTmp
}
