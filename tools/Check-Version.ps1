# Verifies that every place that carries the application version agrees with
# scripts/shield/app_info.gd (the single source of truth). Exit code 1 on mismatch.
$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = [Text.UTF8Encoding]::new($false) } catch {}
$root = Split-Path -Parent $PSScriptRoot
function Read-Text([string]$relative) { [IO.File]::ReadAllText((Join-Path $root $relative), [Text.Encoding]::UTF8) }
function Find-Match([string]$text, [string]$pattern, [string]$what) {
    $m = [regex]::Match($text, $pattern, 'Multiline')
    if (-not $m.Success) { throw "$what 을(를) 찾을 수 없습니다." }
    return $m.Groups[1].Value
}
$version = Find-Match (Read-Text 'scripts/shield/app_info.gd') '^const VERSION := "([^"]+)"' 'app_info.gd 의 VERSION'
if ($version -notmatch '^\d+\.\d+\.\d+$') { throw "VERSION '$version' 은(는) 의미적 버전(MAJOR.MINOR.PATCH)이 아닙니다." }
$expected = [ordered]@{
    'project.godot config/version'      = (Find-Match (Read-Text 'project.godot') '^config/version="([^"]+)"' 'project.godot 의 config/version')
    'export_presets.cfg file_version'   = (Find-Match (Read-Text 'export_presets.cfg') '^application/file_version="([^"]+)"' 'export_presets.cfg 의 file_version')
    'export_presets.cfg product_version'= (Find-Match (Read-Text 'export_presets.cfg') '^application/product_version="([^"]+)"' 'export_presets.cfg 의 product_version')
    'CHANGELOG.md 최신 항목'             = (Find-Match (Read-Text 'CHANGELOG.md') '^## \[(\d+\.\d+\.\d+)\]' 'CHANGELOG.md 의 최신 버전 항목')
}
$want = @{ 'project.godot config/version' = $version; 'export_presets.cfg file_version' = "$version.0"; 'export_presets.cfg product_version' = "$version.0"; 'CHANGELOG.md 최신 항목' = $version }
$bad = 0
foreach ($key in $expected.Keys) {
    if ($expected[$key] -ne $want[$key]) { Write-Output ("불일치: {0} = {1} (기대값 {2})" -f $key, $expected[$key], $want[$key]); $bad++ }
}
if ($bad -gt 0) { Write-Output "app_info.gd 의 VERSION($version)에 맞게 위 파일들을 고치세요."; exit 1 }
Write-Output "버전 일치: $version"
exit 0
