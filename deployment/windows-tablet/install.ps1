# Run from the project as the Windows account used at the tablet.
$ErrorActionPreference='Stop'
$root=Join-Path $env:LOCALAPPDATA 'TirednessWarning'
$project=Join-Path $env:USERPROFILE 'Github\TirednessWarning'
$ffmpeg=Join-Path $env:LOCALAPPDATA 'Programs\TirednessWarning\ffmpeg\ffmpeg.exe'
foreach ($path in @("$project\compose.yaml","$project\faceJavaServer\go2rtc\go2rtc.exe",$ffmpeg)) {
    if (!(Test-Path -LiteralPath $path -PathType Leaf)) { throw "Missing $path" }
}
$null=New-Item -ItemType Directory -Path $root -Force
foreach ($file in 'website.ps1','camera.ps1','restart.yaml','camera-update.yaml') {
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot $file) -Destination $root -Force
}
$who=New-ScheduledTaskPrincipal -UserId $env:USERNAME -LogonType Interactive -RunLevel Limited
$ps="$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
$prefix='-NoProfile -NonInteractive -NoLogo -WindowStyle Hidden -ExecutionPolicy RemoteSigned -File '
$camera=New-ScheduledTaskAction -Execute $ps -Argument ($prefix+'"'+$root+'\camera.ps1"')
$site=New-ScheduledTaskAction -Execute $ps -Argument ($prefix+'"'+$root+'\website.ps1" -Action Start -Background')
$camSettings=New-ScheduledTaskSettingsSet -ExecutionTimeLimit ([TimeSpan]::Zero) -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1) -MultipleInstances IgnoreNew
$webSettings=New-ScheduledTaskSettingsSet -ExecutionTimeLimit (New-TimeSpan -Minutes 25) -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -MultipleInstances IgnoreNew
$trigger=New-ScheduledTaskTrigger -AtLogOn -User $env:USERNAME
$trigger.Delay='PT10S'
$null=Register-ScheduledTask -TaskName 'TirednessWarning-Camera' -Principal $who -Action $camera -Settings $camSettings -Force
$null=Register-ScheduledTask -TaskName 'TirednessWarning-Website' -Principal $who -Action $site -Settings $webSettings -Trigger $trigger -Force
$run='HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
$current=(Get-ItemProperty -LiteralPath $run -Name 'Docker Desktop' -ErrorAction SilentlyContinue).'Docker Desktop'
if ($current -eq "$env:LOCALAPPDATA\Programs\DockerDesktop\Docker Desktop.exe" -or $current -eq "$env:ProgramFiles\Docker\Docker\Docker Desktop.exe") {
    Remove-ItemProperty -LiteralPath $run -Name 'Docker Desktop'
}
Start-ScheduledTask -TaskName 'TirednessWarning-Website'
