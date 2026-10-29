param([Parameter(Mandatory = $true)][ValidateRange(0, 3)][int]$Lane)
$ErrorActionPreference = 'Stop'
$root = [System.IO.Path]::GetFullPath((Get-Location).Path)
$snapshot = [System.IO.Path]::GetFullPath((Join-Path $root '.scratch/shield-experiments/reference-snapshot'))
if (-not $snapshot.StartsWith($root + [System.IO.Path]::DirectorySeparatorChar, [System.StringComparison]::OrdinalIgnoreCase)) { throw 'Snapshot is outside the project.' }
$dataFolder = Join-Path $snapshot 'docs/validation/shield-experiments'
$launch = Get-Content -LiteralPath (Join-Path $dataFolder 'reference-launch.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$schedulePath = Join-Path $dataFolder 'reference-schedule.json'
if ((Get-FileHash -LiteralPath $schedulePath -Algorithm SHA256).Hash.ToLowerInvariant() -ne $launch.schedule_sha256) { throw 'The saved execution schedule changed.' }
if ([DateTimeOffset]::UtcNow.ToUnixTimeSeconds() -ge [double]$launch.deadline_unix_s) { throw 'The shared eight-hour deadline has passed; no additional computation was started.' }
$processes = @(Get-CimInstance Win32_Process -ErrorAction Stop)
$snapshotPattern = [regex]::Escape($snapshot)
$lanePattern = '--\s+' + $Lane + '(?:\s|$)'
$matching = @($processes | Where-Object { $_.CommandLine -and $_.CommandLine -match $snapshotPattern -and $_.CommandLine -match 'reference_worker\.gd' -and $_.CommandLine -match $lanePattern })
if ($matching.Count -gt 0) { throw "Lane $Lane is already running; no duplicate was started." }
$schedule = Get-Content -LiteralPath $schedulePath -Raw -Encoding UTF8 | ConvertFrom-Json
$stage = $schedule.options | Where-Object { $_.stage -eq $schedule.chosen_stage }
$lanePlan = $stage.assignment.lanes | Where-Object { $_.index -eq $Lane }
$missing = @($lanePlan.tasks | Where-Object { -not (Test-Path -LiteralPath (Join-Path $dataFolder ('reference-parts/done-' + $_.id + '.json'))) })
if ($missing.Count -eq 0) { throw "Lane $Lane already has a completion marker for every group." }
$envFolder = Join-Path $snapshot 'session-env'
$env:APPDATA = Join-Path $envFolder 'app'
$env:LOCALAPPDATA = Join-Path $envFolder 'local'
$env:TEMP = Join-Path $envFolder 'tmp'
$env:TMP = $env:TEMP
$stamp = [DateTime]::Now.ToString('yyyyMMdd-HHmmss-fff')
$stdout = Join-Path $envFolder "logs/lane-$Lane-resume-$stamp.out"
$stderr = Join-Path $envFolder "logs/lane-$Lane-resume-$stamp.err"
if ((Test-Path -LiteralPath $stdout) -or (Test-Path -LiteralPath $stderr)) { throw 'A resume log already exists.' }
$godot = 'C:\Users\woolr\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe'
$arguments = '--headless --path "{0}" --script res://.scratch/shield-experiments/reference_worker.gd -- {1}' -f $snapshot, $Lane
$process = Start-Process -FilePath $godot -ArgumentList $arguments -WindowStyle Hidden -PassThru -RedirectStandardOutput $stdout -RedirectStandardError $stderr
$record = @{lane=$Lane; pid=$process.Id; stdout=$stdout; stderr=$stderr; started_unix_s=[DateTimeOffset]::UtcNow.ToUnixTimeSeconds(); deadline_unix_s=$launch.deadline_unix_s}
$recordPath = Join-Path $dataFolder "reference-resume-$Lane-$stamp.json"
[System.IO.File]::WriteAllText($recordPath, ($record | ConvertTo-Json -Depth 10), [System.Text.UTF8Encoding]::new($false))
Write-Output "RESUMED lane=$Lane pid=$($process.Id); record=$recordPath"
