param([string]$Script='shield_fidelity_tests',[switch]$CheckOnly,[string[]]$UserArgs=@())
$ErrorActionPreference='Stop'
$taskRoot=(Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$env:APPDATA=Join-Path $PSScriptRoot 'profile\appdata'
$env:LOCALAPPDATA=Join-Path $PSScriptRoot 'profile\localdata'
$env:TEMP=Join-Path $PSScriptRoot 'profile\tmp';$env:TMP=$env:TEMP
New-Item -ItemType Directory -Path $env:APPDATA,$env:LOCALAPPDATA,$env:TEMP -Force | Out-Null
$taskResource=if($Script.Contains('/')){'res://'+$Script}else{'res://tests/'+$Script+'.gd'}
$taskArgs=@('--headless','--path',$taskRoot,'--log-file',(Join-Path $PSScriptRoot ($Script.Replace('/','-')+'.engine.log')),'--script',$taskResource)
if($CheckOnly){$taskArgs+='--check-only'}
if($UserArgs.Count -gt 0){$taskArgs+='--'; $taskArgs+=$UserArgs}
& 'C:\Users\woolr\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe' @taskArgs
exit $LASTEXITCODE
