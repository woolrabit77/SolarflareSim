<#
.SYNOPSIS
  Builds the Windows release package: build\SolarWindLab-<version>-win64\ and the .zip next to it.
.DESCRIPTION
  1. checks the version numbers, 2. runs tools\Test-Fast.ps1 (unless -SkipTests),
  3. copies the needed project files to a staging folder (the working tree is never modified;
     the build id is stamped into the staged app_info.gd), 4. exports with Godot,
  5. adds docs and licences, verifies the package, 6. writes SHA256SUMS.txt and the zip,
  7. compiles installer\SolarWindLab.iss into SolarWindLab-<version>-win64-setup.exe when Inno Setup 6 is found,
     and tests a silent per-user install + uninstall into a throw-away folder.
.PARAMETER GodotPath   Godot 4.7.x console executable (default: tools\Find-Godot.ps1).
.PARAMETER IsccPath    Inno Setup 6 ISCC.exe (default: environment variable ISCC, PATH, then the usual install folders).
.PARAMETER NoSetup     Do not build the setup.exe.
.PARAMETER SkipTests   Do not run the fast tests first.
.PARAMETER SkipDocCheck Do not fail when docs/manual.md or docs/file-formats.md lag behind recorder.gd / config.gd (tools\check-docs.py).
.PARAMETER WithCuda    Also ship the optional NVRTC DLLs (the lab itself always uses the native CPU kernel).
.PARAMETER NoZip       Only create the folder.
.PARAMETER NoSmoke     Do not start the exported exe (headless) for a short smoke test.
#>
param(
    [string]$GodotPath,
    [switch]$SkipTests,
    [switch]$SkipDocCheck,
    [switch]$WithCuda,
    [switch]$NoZip,
    [switch]$NoSmoke,
    [string]$IsccPath,
    [switch]$NoSetup
)
$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = [Text.UTF8Encoding]::new($false) } catch {}
$root = Split-Path -Parent $PSScriptRoot
$started = Get-Date

function Fail([string]$message) {
    Write-Host ''
    Write-Host "빌드 실패: $message" -ForegroundColor Red
    exit 1
}
function Step([string]$text) { Write-Host ''; Write-Host "== $text" -ForegroundColor Cyan }

# Runs a native program, captures stdout+stderr into a file without PowerShell turning stderr into errors.
function Invoke-Native([string]$exe, [string[]]$arguments, [string]$logPath) {
    $out = [IO.Path]::GetTempFileName(); $err = [IO.Path]::GetTempFileName()
    try {
        $quoted = ($arguments | ForEach-Object { if ($_ -match '[\s"]') { '"' + ($_ -replace '"', '\"') + '"' } else { $_ } }) -join ' '
        $p = Start-Process -FilePath $exe -ArgumentList $quoted -NoNewWindow -Wait -PassThru -RedirectStandardOutput $out -RedirectStandardError $err
        # Get-Content -Raw gives $null for an empty file (e.g. `git status` of a clean tree): always return a string.
        $text = "$(Get-Content -LiteralPath $out -Raw -Encoding UTF8)$(Get-Content -LiteralPath $err -Raw -Encoding UTF8)"
        if ($logPath) { [IO.File]::WriteAllText($logPath, $text, [Text.UTF8Encoding]::new($false)) }
        return [pscustomobject]@{ ExitCode = $p.ExitCode; Output = $text }
    } finally { Remove-Item -LiteralPath $out, $err -Force -ErrorAction SilentlyContinue }
}

try {
    # ---- 1. version consistency
    Step '버전 확인'
    & (Join-Path $PSScriptRoot 'Check-Version.ps1')
    if ($LASTEXITCODE -ne 0) { Fail '버전 번호가 일치하지 않습니다.' }
    $appInfo = [IO.File]::ReadAllText((Join-Path $root 'scripts\shield\app_info.gd'), [Text.Encoding]::UTF8)
    $version = [regex]::Match($appInfo, '(?m)^const VERSION := "([^"]+)"').Groups[1].Value
    $website = [regex]::Match($appInfo, '(?m)^const WEBSITE := "([^"]+)"').Groups[1].Value

    # ---- 1b. documentation drift (needs Godot to re-dump the channel table)
    Step '문서 점검'
    try { $godot = & (Join-Path $PSScriptRoot 'Find-Godot.ps1') -GodotPath $GodotPath }
    catch { Fail 'Godot 4.7을 찾지 못했습니다. 환경 변수 GODOT_BIN 또는 -GodotPath 에 godot 콘솔 실행 파일 경로를 지정하세요.' }
    $py =Get-Command python -ErrorAction SilentlyContinue
    if (-not $py) { Fail 'python 을 찾을 수 없습니다. 문서 점검, 문서 HTML 생성, 패키지 검사에 필요합니다.' }
    $docCheck = Invoke-Native $py.Source @('-I', (Join-Path $PSScriptRoot 'check-docs.py'), '--godot', $godot) $null
    Write-Host ($docCheck.Output.Trim())
    if ($docCheck.ExitCode -ne 0) {
        if ($SkipDocCheck) { Write-Host '주의: 문서가 코드보다 오래되었지만 -SkipDocCheck 로 계속합니다.' -ForegroundColor Yellow }
        else { Fail '문서가 코드(채널, 단축키, 스키마, 설정 키)와 맞지 않습니다. python tools/check-docs.py --update --godot <godot> 를 실행하고 docs/ 를 확인하세요. (-SkipDocCheck 로 건너뛸 수 있음)' }
    }

    # ---- 2. tests
    if ($SkipTests) { Write-Host '테스트 생략(-SkipTests)' -ForegroundColor Yellow }
    else {
        Step '빠른 테스트'
        $testArgs = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', (Join-Path $PSScriptRoot 'Test-Fast.ps1'))
        if ($GodotPath) { $testArgs += @('-GodotPath', $GodotPath) }
        & powershell.exe @testArgs
        if ($LASTEXITCODE -ne 0) { Fail '빠른 테스트가 실패했습니다. 위 출력을 확인하세요. 테스트를 건너뛰려면 -SkipTests.' }
    }

    # ---- 3. tools and templates
    Step '도구 확인'
    $engineVersion = (Invoke-Native $godot @('--version') $null).Output.Trim()
    $templateName = ($engineVersion -split '\.official')[0]
    $templateDir = Join-Path $env:APPDATA "Godot\export_templates\$templateName"
    $templateExe = Join-Path $templateDir 'windows_release_x86_64.exe'
    if (-not (Test-Path -LiteralPath $templateExe)) {
        Write-Host ''
        Write-Host "내보내기 템플릿이 없습니다: $templateExe" -ForegroundColor Red
        Write-Host "해결 방법:" -ForegroundColor Yellow
        Write-Host "  1) Godot 편집기 > 편집기 > 내보내기 템플릿 관리 > 다운로드 후 설치 ($templateName)"
        Write-Host "  2) 또는 https://godotengine.org/ 에서 Godot_v$($templateName -replace '\.stable','-stable')_export_templates.tpz 를 받아"
        Write-Host "     압축을 풀고 templates 폴더의 내용을 다음 폴더에 복사: $templateDir"
        Write-Host "  (엔진 버전과 템플릿 버전은 정확히 같아야 합니다. 현재 엔진: $engineVersion)"
        exit 2
    }
    $python = $py

    # ---- 4. build id
    $hash = 'nogit'; $dirty = ''
    $git = Get-Command git -ErrorAction SilentlyContinue
    if ($git) {
        $h = (Invoke-Native $git.Source @('-C', $root, 'rev-parse', '--short=8', 'HEAD') $null)
        if ($h.ExitCode -eq 0) { $hash = $h.Output.Trim() }
        $s = (Invoke-Native $git.Source @('-C', $root, 'status', '--porcelain', '--untracked-files=no') $null)
        if ($s.ExitCode -eq 0 -and $s.Output.Trim()) { $dirty = '-dirty' }
    }
    $build = "$hash$dirty-" + (Get-Date -Format 'yyyyMMdd')
    Write-Host "버전 $version, 빌드 $build, 엔진 $engineVersion"

    # ---- 5. staging copy (never touches the working tree)
    Step '스테이징 복사'
    $buildRoot = Join-Path $root 'build'
    $stage = Join-Path $buildRoot '.stage'
    $name = "SolarWindLab-$version-win64"
    $pkg = Join-Path $buildRoot $name
    $zipPath = "$pkg.zip"
    $setupPath = Join-Path $buildRoot "$name-setup.exe"
    foreach ($path in @($stage, $pkg, $zipPath, "$zipPath.sha256", $setupPath, "$setupPath.sha256")) { if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path -Recurse -Force } }
    New-Item -ItemType Directory -Path $stage, $pkg, (Join-Path $stage 'native\bin') | Out-Null
    foreach ($file in @('project.godot', 'export_presets.cfg')) { Copy-Item -LiteralPath (Join-Path $root $file) -Destination $stage }
    foreach ($dir in @('scenes', 'scripts', 'assets')) { Copy-Item -LiteralPath (Join-Path $root $dir) -Destination $stage -Recurse }
    foreach ($file in Get-ChildItem -LiteralPath (Join-Path $root 'native') -File | Where-Object { $_.Name -like 'solar_wind.gdextension*' }) { Copy-Item -LiteralPath $file.FullName -Destination (Join-Path $stage 'native') }
    Copy-Item -LiteralPath (Join-Path $root 'native\bin\solar_wind.dll') -Destination (Join-Path $stage 'native\bin')
    # shown by the app's Help > About > licences (res://native/THIRD_PARTY_NOTICES.txt, kept via include_filter)
    Copy-Item -LiteralPath (Join-Path $root 'native\THIRD_PARTY_NOTICES.txt') -Destination (Join-Path $stage 'native')
    $gdext = Join-Path $stage 'native\solar_wind.gdextension'
    if ($WithCuda) {
        foreach ($f in @('nvrtc64_120_0.dll', 'nvrtc-builtins64_129.dll')) { Copy-Item -LiteralPath (Join-Path $root "native\bin\$f") -Destination (Join-Path $stage 'native\bin') }
    } else {
        # The lab always runs the native CPU kernel; drop the optional CUDA dependency from the staged copy.
        $text = [IO.File]::ReadAllText($gdext)
        $text = [regex]::Replace($text, '(?ms)^\[dependencies\].*?(?=^\[|\z)', '')
        [IO.File]::WriteAllText($gdext, $text, [Text.UTF8Encoding]::new($false))
    }
    $stagedInfo = Join-Path $stage 'scripts\shield\app_info.gd'
    $info = [IO.File]::ReadAllText($stagedInfo, [Text.Encoding]::UTF8)
    $stamped = [regex]::Replace($info, '(?m)^const BUILD := "[^"]*"', ('const BUILD := "' + $build + '"'))
    if ($stamped -eq $info) { Fail 'app_info.gd 에서 BUILD 상수를 찾지 못했습니다.' }
    [IO.File]::WriteAllText($stagedInfo, $stamped, [Text.UTF8Encoding]::new($false))
    $logDir = Join-Path $buildRoot 'logs'
    New-Item -ItemType Directory -Path $logDir -Force | Out-Null

    # ---- 6. import + export
    Step 'Godot 가져오기 / 내보내기'
    $import = Invoke-Native $godot @('--headless', '--path', $stage, '--import') (Join-Path $logDir 'import.log')
    if ($import.ExitCode -ne 0) { Fail "가져오기가 실패했습니다(종료 코드 $($import.ExitCode)). build\logs\import.log 를 보세요." }
    $exportExe = Join-Path $pkg 'SolarWindLab.exe'
    $export = Invoke-Native $godot @('--headless', '--path', $stage, '--export-release', 'Windows Desktop', $exportExe) (Join-Path $logDir 'export.log')
    $errors = @($export.Output -split "`r?`n" | Where-Object { $_ -match 'SCRIPT ERROR|ERROR:|Export failed|No export template' })
    if ($export.ExitCode -ne 0 -or $errors.Count -gt 0 -or -not (Test-Path -LiteralPath $exportExe)) {
        $errors | Select-Object -First 10 | ForEach-Object { Write-Host $_ }
        Fail "내보내기가 실패했습니다(종료 코드 $($export.ExitCode)). build\logs\export.log 를 보세요."
    }
    # Godot also drops dependency/debug files next to the exe; keep only what runs.
    Get-ChildItem -LiteralPath $pkg -Recurse -File | Where-Object { $_.Extension -in '.pdb', '.lib' -or $_.Name -like '~*' } | Remove-Item -Force

    # ---- 7. documentation and licences
    Step '문서와 라이선스'
    $docs = Invoke-Native $python.Source @('-I', (Join-Path $PSScriptRoot 'build-docs.py'), $pkg) $null
    if ($docs.ExitCode -ne 0) { Write-Host $docs.Output; Fail '문서 HTML 생성이 실패했습니다.' }
    Write-Host ($docs.Output.Trim())
    $readme = [IO.File]::ReadAllText((Join-Path $root 'docs\release\README.txt'), [Text.Encoding]::UTF8)
    $readme = $readme.Replace('{VERSION}', $version).Replace('{BUILD}', $build).Replace('{WEBSITE}', $website) -replace "`r?`n", "`r`n"
    [IO.File]::WriteAllText((Join-Path $pkg 'README.txt'), $readme, [Text.UTF8Encoding]::new($true))
    foreach ($file in @('CHANGELOG.md', 'LICENSE-NOTICE.md')) { Copy-Item -LiteralPath (Join-Path $root $file) -Destination $pkg }
    $licenses = Join-Path $pkg 'licenses'
    New-Item -ItemType Directory -Path $licenses | Out-Null
    $licenseFiles = [ordered]@{
        'assets\fonts\OFL.txt'                    = 'OFL-NotoSansKR.txt'
        'native\THIRD_PARTY_NOTICES.txt'          = 'THIRD_PARTY_NOTICES.txt'
        'native\licenses\Apache-2.0.txt'          = 'Apache-2.0.txt'
        'native\licenses\SWMF-data-LICENSE.txt'   = 'SWMF-data-LICENSE.txt'
        'native\licenses\MinGW-w64-COPYING.txt'   = 'MinGW-w64-COPYING.txt'
        'native\licenses\Zig-LICENSE.txt'         = 'Zig-LICENSE.txt'
    }
    if ($WithCuda) { $licenseFiles['native\bin\License.txt'] = 'NVIDIA-NVRTC-License.txt' }
    foreach ($src in $licenseFiles.Keys) {
        $from = Join-Path $root $src
        if (-not (Test-Path -LiteralPath $from)) { Fail "라이선스 문서가 없습니다: $src" }
        Copy-Item -LiteralPath $from -Destination (Join-Path $licenses $licenseFiles[$src])
    }
    $dump = Invoke-Native $godot @('--headless', '--path', $root, '--script', 'res://tools/dump_godot_licenses.gd', '--', (Join-Path $licenses 'Godot-LICENSE-and-third-party.txt')) $null
    if (-not (Test-Path -LiteralPath (Join-Path $licenses 'Godot-LICENSE-and-third-party.txt'))) { Write-Host $dump.Output; Fail 'Godot 라이선스 문서를 만들지 못했습니다.' }

    # ---- 8. package verification
    Step '패키지 검사'
    $allowedTop = @('SolarWindLab.exe', 'solar_wind.dll', 'README.txt', 'manual.html', 'file-formats.html', 'CHANGELOG.md', 'LICENSE-NOTICE.md', 'licenses', 'images')
    if ($WithCuda) { $allowedTop += @('nvrtc64_120_0.dll', 'nvrtc-builtins64_129.dll') }
    $unexpected = @(Get-ChildItem -LiteralPath $pkg | Where-Object { $allowedTop -notcontains $_.Name })
    if ($unexpected.Count -gt 0) { Fail ('예상하지 못한 파일이 패키지에 있습니다: ' + (($unexpected | ForEach-Object Name) -join ', ')) }
    foreach ($must in @('SolarWindLab.exe', 'solar_wind.dll', 'README.txt', 'manual.html', 'file-formats.html')) {
        if (-not (Test-Path -LiteralPath (Join-Path $pkg $must))) { Fail "패키지에 $must 이(가) 없습니다." }
    }
    $pck = Invoke-Native $python.Source @('-I', (Join-Path $PSScriptRoot 'list-pck.py'), $exportExe, '--check', 'assets/research/omni-event.json', 'assets/fonts/OFL.txt', 'native/solar_wind.gdextension', 'native/THIRD_PARTY_NOTICES.txt', 'project.binary') (Join-Path $logDir 'pck-files.log')
    Write-Host (($pck.Output -split "`r?`n" | Select-Object -First 1))
    if ($pck.ExitCode -ne 0) { Write-Host $pck.Output; Fail '내장 PCK 내용 검사가 실패했습니다(필요한 파일 누락 또는 금지된 파일 포함).' }
    $versionInfo = (Get-Item -LiteralPath $exportExe).VersionInfo
    if ($versionInfo.FileVersion -ne "$version.0" -or $versionInfo.ProductVersion -ne "$version.0") { Fail "exe 의 버전 정보($($versionInfo.FileVersion))가 $version.0 과 다릅니다." }
    Write-Host "exe 버전 정보: 파일 $($versionInfo.FileVersion), 제품 $($versionInfo.ProductVersion), 회사 '$($versionInfo.CompanyName)'"
    if ($versionInfo.CompanyName -like 'TODO*') { Write-Host '주의: 회사명/저작권이 아직 TODO 자리표시자입니다(export_presets.cfg).' -ForegroundColor Yellow }

    # ---- 9. smoke test on a throw-away copy (the app writes an exports\ folder next to the exe)
    if ($NoSmoke) { Write-Host '실행 검사 생략(-NoSmoke)' -ForegroundColor Yellow }
    else {
        Step '실행 검사(헤드리스, 창 없음)'
        $smoke = Join-Path $buildRoot '.smoke'
        if (Test-Path -LiteralPath $smoke) { Remove-Item -LiteralPath $smoke -Recurse -Force }
        New-Item -ItemType Directory -Path $smoke | Out-Null
        Copy-Item -LiteralPath $exportExe, (Join-Path $pkg 'solar_wind.dll') -Destination $smoke
        $smokeLog = Join-Path $logDir 'smoke.log'
        $run = Invoke-Native (Join-Path $smoke 'SolarWindLab.exe') @('--headless', '--quit-after', '120', '--log-file', $smokeLog) $null
        $logText = if (Test-Path -LiteralPath $smokeLog) { [IO.File]::ReadAllText($smokeLog) } else { '' }
        $bad = @(($run.Output + "`n" + $logText) -split "`r?`n" | Where-Object { $_ -match 'SCRIPT ERROR|ERROR:|Parse Error|Failed to load|Can''t open' })
        $ranApp = Test-Path -LiteralPath (Join-Path $smoke 'exports')
        Remove-Item -LiteralPath $smoke -Recurse -Force
        if ($run.ExitCode -ne 0 -or $bad.Count -gt 0) {
            $bad | Select-Object -First 10 | ForEach-Object { Write-Host $_ }
            Fail "내보낸 exe 의 실행 검사가 실패했습니다(종료 코드 $($run.ExitCode)). build\logs\smoke.log 를 보세요."
        }
        if (-not $ranApp) { Write-Host '주의: 앱이 exports 폴더를 만들지 않았습니다(UI 시작 여부를 확인하지 못함).' -ForegroundColor Yellow }
        Write-Host '내보낸 exe 가 오류 없이 시작하고 종료했습니다.'
    }

    # ---- 10. checksums and zip
    Step 'SHA256SUMS.txt 와 zip'
    $sumLines = foreach ($file in (Get-ChildItem -LiteralPath $pkg -Recurse -File | Sort-Object FullName)) {
        $rel = $file.FullName.Substring($pkg.Length + 1).Replace('\', '/')
        '{0} *{1}' -f (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash.ToLowerInvariant(), $rel
    }
    [IO.File]::WriteAllText((Join-Path $pkg 'SHA256SUMS.txt'), (($sumLines -join "`n") + "`n"), [Text.UTF8Encoding]::new($false))
    if (-not $NoZip) {
        Add-Type -AssemblyName System.IO.Compression
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $zip = [IO.Compression.ZipFile]::Open($zipPath, 'Create')
        try {
            foreach ($file in (Get-ChildItem -LiteralPath $pkg -Recurse -File | Sort-Object FullName)) {
                $entry = $name + '/' + $file.FullName.Substring($pkg.Length + 1).Replace('\', '/')
                [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, $file.FullName, $entry, [IO.Compression.CompressionLevel]::Optimal)
            }
        } finally { $zip.Dispose() }
        $zipHash = (Get-FileHash -LiteralPath $zipPath -Algorithm SHA256).Hash.ToLowerInvariant()
        [IO.File]::WriteAllText("$zipPath.sha256", "$zipHash *$name.zip`n", [Text.UTF8Encoding]::new($false))
    }
    Remove-Item -LiteralPath $stage -Recurse -Force

    # ---- 10b. installer (optional: needs Inno Setup 6)
    $setupHash = $null
    if ($NoSetup) { Write-Host '설치 프로그램 생략(-NoSetup)' -ForegroundColor Yellow }
    else {
        Step '설치 프로그램(setup.exe)'
        $iscc = $null
        foreach ($candidate in @($IsccPath, $env:ISCC, (Get-Command ISCC.exe -ErrorAction SilentlyContinue | ForEach-Object Source),
                (Join-Path $env:LOCALAPPDATA 'Programs\Inno Setup 6\ISCC.exe'), (Join-Path ${env:ProgramFiles(x86)} 'Inno Setup 6\ISCC.exe'), (Join-Path $env:ProgramFiles 'Inno Setup 6\ISCC.exe'))) {
            if ($candidate -and (Test-Path -LiteralPath $candidate)) { $iscc = $candidate; break }
        }
        if (-not $iscc) {
            if ($IsccPath) { Fail "ISCC.exe 를 찾지 못했습니다: $IsccPath" }
            Write-Host '주의: Inno Setup 6(ISCC.exe)이 없어 setup.exe 를 만들지 않았습니다. winget install JRSoftware.InnoSetup 으로 설치하거나 -IsccPath 를 지정하세요.' -ForegroundColor Yellow
        } else {
            $compile = Invoke-Native $iscc @('/Q', "/DAppVersion=$version", "/DSourceDir=$pkg", "/DOutputDir=$buildRoot", (Join-Path $root 'installer\SolarWindLab.iss')) (Join-Path $logDir 'setup.log')
            if ($compile.ExitCode -ne 0 -or -not (Test-Path -LiteralPath $setupPath)) { Write-Host $compile.Output; Fail "설치 프로그램 컴파일이 실패했습니다(종료 코드 $($compile.ExitCode)). build\logs\setup.log 를 보세요." }
            # Silent install + uninstall into a throw-away folder. Skipped when the app is already installed for this
            # user: the test would take over the real installation's uninstall entry.
            $uninstallKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\{508F8D21-82A6-40DC-945F-D3B3C805AECD}_is1'
            if ($NoSmoke) { Write-Host '설치 검사 생략(-NoSmoke)' -ForegroundColor Yellow }
            elseif (Test-Path -LiteralPath $uninstallKey) { Write-Host '주의: 이 사용자에게 이미 설치되어 있어 설치/제거 검사를 건너뜁니다.' -ForegroundColor Yellow }
            else {
                $trial = Join-Path $buildRoot '.setup-test'
                if (Test-Path -LiteralPath $trial) { Remove-Item -LiteralPath $trial -Recurse -Force }
                $install = Invoke-Native $setupPath @('/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART', '/TASKS=',"/LOG=$(Join-Path $logDir 'setup-install.log')", "/DIR=$trial") $null
                $missing = @(foreach ($line in [IO.File]::ReadAllLines((Join-Path $pkg 'SHA256SUMS.txt'))) {
                    $hashText, $rel = $line -split ' \*', 2
                    $file = Join-Path $trial $rel
                    if (-not (Test-Path -LiteralPath $file) -or (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash.ToLowerInvariant() -ne $hashText) { $rel }
                })
                $registered = Test-Path -LiteralPath $uninstallKey
                $uninstaller = Join-Path $trial 'unins000.exe'
                $removed = $null
                if (Test-Path -LiteralPath $uninstaller) {
                    $removed = Invoke-Native $uninstaller @('/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART') $null
                    # unins000.exe hands over to a temporary copy of itself and returns at once: wait for that copy.
                    for ($i = 0; $i -lt 60 -and ((Test-Path -LiteralPath $uninstaller) -or (Test-Path -LiteralPath $uninstallKey)); $i++) { Start-Sleep -Milliseconds 500 }
                }
                $leftover = @(Get-ChildItem -LiteralPath $trial -Recurse -File -ErrorAction SilentlyContinue)
                $stillRegistered = Test-Path -LiteralPath $uninstallKey
                if (Test-Path -LiteralPath $trial) { Remove-Item -LiteralPath $trial -Recurse -Force }
                if ($install.ExitCode -ne 0 -or $missing.Count -gt 0 -or -not $registered) { Fail "설치 검사 실패: 종료 코드 $($install.ExitCode), 다르거나 없는 파일 $($missing.Count)개, 제거 항목 등록 $registered. build\logs\setup-install.log 를 보세요." }
                if ($null -eq $removed -or $removed.ExitCode -ne 0 -or $leftover.Count -gt 0 -or $stillRegistered) { Fail "제거 검사 실패: 남은 파일 $($leftover.Count)개, 제거 항목 남음 $stillRegistered." }
                Write-Host '조용한 설치 → 파일 해시 일치 → 제거까지 확인했습니다.'
            }
            $setupHash = (Get-FileHash -LiteralPath $setupPath -Algorithm SHA256).Hash.ToLowerInvariant()
            [IO.File]::WriteAllText("$setupPath.sha256", "$setupHash *$name-setup.exe`n", [Text.UTF8Encoding]::new($false))
        }
    }

    # ---- 11. summary
    Step '요약'
    $files = @(Get-ChildItem -LiteralPath $pkg -Recurse -File)
    Write-Host ("버전        : {0} (빌드 {1})" -f $version, $build)
    Write-Host ("패키지 폴더 : {0}" -f $pkg)
    Write-Host ("파일 {0}개, {1:N1} MB" -f $files.Count, (($files | Measure-Object Length -Sum).Sum / 1MB))
    foreach ($file in $files) { Write-Host ('  {0,12:N0}  {1}' -f $file.Length, $file.FullName.Substring($pkg.Length + 1)) }
    if (-not $NoZip) {
        Write-Host ("zip         : {0} ({1:N1} MB)" -f $zipPath, ((Get-Item -LiteralPath $zipPath).Length / 1MB))
        Write-Host ("zip SHA-256 : {0}" -f $zipHash)
    }
    if ($setupHash) {
        Write-Host ("setup       : {0} ({1:N1} MB)" -f $setupPath, ((Get-Item -LiteralPath $setupPath).Length / 1MB))
        Write-Host ("setup SHA-256: {0}" -f $setupHash)
    }
    if ($SkipTests) { Write-Host '주의: 테스트를 실행하지 않았습니다.' -ForegroundColor Yellow }
    Write-Host ("완료: {0:N0} 초" -f ((Get-Date) - $started).TotalSeconds) -ForegroundColor Green
} catch {
    Fail $_.Exception.Message
}
