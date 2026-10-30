$ErrorActionPreference = 'Stop'
$root = [System.IO.Path]::GetFullPath((Get-Location).Path)
$snapshot = [System.IO.Path]::GetFullPath((Join-Path $root '.scratch/shield-experiments/reference-snapshot'))
if (-not $snapshot.StartsWith($root + [System.IO.Path]::DirectorySeparatorChar, [System.StringComparison]::OrdinalIgnoreCase)) { throw 'Snapshot is outside the project.' }
$folder = Join-Path $snapshot 'docs/validation/shield-experiments'
$launch = Get-Content -LiteralPath (Join-Path $folder 'reference-launch.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$schedule = Join-Path $folder 'reference-schedule.json'
if ((Get-FileHash -LiteralPath $schedule -Algorithm SHA256).Hash.ToLowerInvariant() -ne $launch.schedule_sha256) { throw 'The frozen schedule changed.' }
if ([DateTimeOffset]::UtcNow.ToUnixTimeSeconds() -ge [double]$launch.deadline_unix_s) { throw 'The shared eight-hour deadline has passed.' }
$scriptPath = [System.IO.Path]::GetFullPath((Join-Path $root '.scratch/shield-experiments/priority_reference_worker.gd'))
$snapshotPattern = [regex]::Escape($snapshot)
$scriptPattern = [regex]::Escape($scriptPath)
$matching = @(Get-CimInstance Win32_Process -ErrorAction Stop | Where-Object { $_.CommandLine -and $_.CommandLine -match $snapshotPattern -and $_.CommandLine -match $scriptPattern })
if ($matching.Count -gt 0) { throw 'The priority worker is already running; no duplicate was started.' }
$environment = Join-Path $snapshot 'session-env'
$env:APPDATA = Join-Path $environment 'app'
$env:LOCALAPPDATA = Join-Path $environment 'local'
$env:TEMP = Join-Path $environment 'tmp'
$env:TMP = $env:TEMP
$stamp = [DateTime]::Now.ToString('yyyyMMdd-HHmmss-fff')
$stdout = Join-Path $environment "logs/priority-storm-$stamp.out"
$stderr = Join-Path $environment "logs/priority-storm-$stamp.err"
if ((Test-Path -LiteralPath $stdout) -or (Test-Path -LiteralPath $stderr)) { throw 'A priority log already exists.' }
$godot = 'C:\Users\woolr\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe'
$arguments = '--headless --path "{0}" --script "{1}"' -f $snapshot,$scriptPath
$process = Start-Process -FilePath $godot -ArgumentList $arguments -WindowStyle Hidden -PassThru -RedirectStandardOutput $stdout -RedirectStandardError $stderr
$record = @{pid=$process.Id; stdout=$stdout; stderr=$stderr; started_unix_s=[DateTimeOffset]::UtcNow.ToUnixTimeSeconds(); deadline_unix_s=$launch.deadline_unix_s; priority_script_sha256=(Get-FileHash -LiteralPath $scriptPath -Algorithm SHA256).Hash.ToLowerInvariant(); scope='2015 event time-series groups already present in the frozen plan; independent checkpoint and result names'}
$recordPath = Join-Path $folder "priority-process-$stamp.json"
[System.IO.File]::WriteAllText($recordPath, ($record | ConvertTo-Json -Depth 10), [System.Text.UTF8Encoding]::new($false))
Write-Output "STARTED priority storm worker pid=$($process.Id); record=$recordPath"
