$ErrorActionPreference = 'Stop'
$projectRoot = [System.IO.Path]::GetFullPath((Get-Location).Path)
$snapshot = [System.IO.Path]::GetFullPath((Join-Path $projectRoot '.scratch/shield-experiments/reference-snapshot'))
if (-not $snapshot.StartsWith($projectRoot + [System.IO.Path]::DirectorySeparatorChar, [System.StringComparison]::OrdinalIgnoreCase)) { throw 'Snapshot is outside the project.' }
$godot = 'C:\Users\woolr\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe'
$folder = Join-Path $snapshot 'docs/validation/shield-experiments'
$schedulePath = Join-Path $folder 'reference-schedule.json'
$launchPath = Join-Path $folder 'reference-launch.json'
if (-not (Test-Path -LiteralPath $schedulePath)) { throw 'Snapshot or schedule is missing.' }
if (Test-Path -LiteralPath $launchPath) { throw 'This snapshot was already launched. Inspect existing lanes and checkpoints before resuming.' }
$schedule = Get-Content -LiteralPath $schedulePath -Raw -Encoding UTF8 | ConvertFrom-Json
if ($schedule.chosen_stage -lt 0 -or $schedule.lane_count -ne 4) { throw 'There is no validated four-lane schedule within the budget.' }
$now = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
$launch = @{started_unix_s=$now; deadline_unix_s=$now+28800; schedule_sha256=(Get-FileHash -LiteralPath $schedulePath -Algorithm SHA256).Hash.ToLowerInvariant(); note='The eight-hour wall-clock limit is shared by all four lanes.'}
$encoded = [System.Text.UTF8Encoding]::new($false)
[System.IO.File]::WriteAllText($launchPath, ($launch | ConvertTo-Json -Depth 10), $encoded)
$environment = Join-Path $snapshot 'session-env'
foreach ($sub in @('app','local','tmp','logs')) { New-Item -ItemType Directory -Path (Join-Path $environment $sub) -Force | Out-Null }
$env:APPDATA = Join-Path $environment 'app'
$env:LOCALAPPDATA = Join-Path $environment 'local'
$env:TEMP = Join-Path $environment 'tmp'
$env:TMP = $env:TEMP
$processes = @()
foreach ($lane in 0..3) {
    $arguments = '--headless --path "{0}" --script res://.scratch/shield-experiments/reference_worker.gd -- {1}' -f $snapshot, $lane
    $stdout = Join-Path $environment "logs/lane-$lane.out"
    $stderr = Join-Path $environment "logs/lane-$lane.err"
    $p = Start-Process -FilePath $godot -ArgumentList $arguments -WindowStyle Hidden -PassThru -RedirectStandardOutput $stdout -RedirectStandardError $stderr
    $processes += @{lane=$lane; pid=$p.Id; stdout=$stdout; stderr=$stderr}
    Write-Output "STARTED lane=$lane pid=$($p.Id)"
}
$record = @{started_unix_s=$now; deadline_unix_s=$now+28800; processes=$processes}
[System.IO.File]::WriteAllText((Join-Path $folder 'reference-processes.json'), ($record | ConvertTo-Json -Depth 10), $encoded)
Write-Output "Deadline: $([DateTimeOffset]::FromUnixTimeSeconds($now+28800).ToLocalTime().ToString('yyyy-MM-dd HH:mm:ss zzz'))"
