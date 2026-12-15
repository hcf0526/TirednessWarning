# Runs as the signed-in user. All Windows listeners stay on the loopback interface.
param([switch]$List)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$ffmpegDir = Join-Path $env:LOCALAPPDATA 'Programs\TirednessWarning\ffmpeg'
$ffmpeg = Join-Path $ffmpegDir 'ffmpeg.exe'
$go = Join-Path $env:USERPROFILE 'Github\TirednessWarning\faceJavaServer\go2rtc\go2rtc.exe'
$config = Join-Path $PSScriptRoot 'camera.yaml'
$enabled = Join-Path $PSScriptRoot 'camera.on'
$log = Join-Path $PSScriptRoot 'camera.log'
$env:Path = "$ffmpegDir;$env:Path"

function Write-CameraEvent([string]$Text) {
    if ((Test-Path $log) -and (Get-Item $log).Length -gt 256KB) { Clear-Content -LiteralPath $log }
    Add-Content -LiteralPath $log -Encoding UTF8 -Value ("$(Get-Date -Format s) $Text")
}

function Get-InputModes([string]$Device) {
    $old = $ErrorActionPreference
    try {
        $ErrorActionPreference = 'Continue'
        $lines = & $ffmpeg -hide_banner -list_options true -f dshow -i "video=$Device" 2>&1
    } finally { $ErrorActionPreference = $old }
    foreach ($line in $lines) {
        if ("$line" -match '(vcodec=mjpeg|pixel_format=yuyv422)\s+min s=(\d+x\d+) fps=([\d.]+) max s=\2 fps=([\d.]+)') {
            $codec,$size = $Matches[1],$Matches[2]
            $min = [double]$Matches[3]
            $rate = [int][Math]::Floor([Math]::Min([double]30,[double]$Matches[4]))
            if ($rate -lt $min -or $rate -lt 10) { continue }
            $ranking = @('1280x720','640x480','640x360','1920x1080').IndexOf($size)
            if ($ranking -lt 0) { continue }
            $format = if ($codec -eq 'vcodec=mjpeg') { '-vcodec mjpeg' } else { '-pixel_format yuyv422' }
            [pscustomobject]@{Device=$Device; Format=$format; Size=$size; Fps=$rate; Rank=$ranking}
        }
    }
}

function Get-CameraModes {
    $devices = @(Get-CimInstance Win32_PnPEntity -Filter "PNPClass='Camera' OR PNPClass='Image'" |
        Where-Object { $_.Present -and $_.ConfigManagerErrorCode -eq 0 -and $_.Name -match 'Front|前置|前摄' } |
        Sort-Object PNPDeviceID)
    foreach ($device in $devices) {
        $name = $device.Name
        if ($name -notmatch '^[\p{L}\d ._()-]+$') { continue }
        Get-InputModes $name | Sort-Object Rank,@{Expression='Fps';Descending=$true},Format -Unique
    }
}

function Start-CameraRelay($Mode) {
    $source = 'exec:ffmpeg -nostdin -hide_banner -loglevel error -f dshow -rtbufsize 32M {0} -video_size {1} -framerate {2} -i "video={3}" -an -vf fps=15 -pix_fmt yuv420p -c:v libx264 -preset ultrafast -tune zerolatency -g 15 -bf 0 -f rtsp -rtsp_transport tcp {{output}}' -f $Mode.Format,$Mode.Size,$Mode.Fps,$Mode.Device
    $yaml = @(
        'api:'
        '  listen: "127.0.0.1:11984"'
        'rtsp:'
        '  listen: "127.0.0.1:18554"'
        'webrtc:'
        '  listen: ""'
        'streams:'
        '  win_cam:'
        "    - '$source'"
    )
    [IO.File]::WriteAllLines($config, $yaml, [Text.UTF8Encoding]::new($false))
    Write-CameraEvent "Starting $($Mode.Device) $($Mode.Size) $($Mode.Fps) $($Mode.Format)"
    Start-Process -FilePath $go -WorkingDirectory $PSScriptRoot -ArgumentList '-config camera.yaml' -WindowStyle Hidden -PassThru -RedirectStandardOutput "$PSScriptRoot\camera-out.log" -RedirectStandardError "$PSScriptRoot\camera-error.log"
}

function Stop-CameraRelay($Process) {
    if (!$Process -or $Process.HasExited) { return }
    $children = @(Get-CimInstance Win32_Process -Filter "Name='ffmpeg.exe' AND ParentProcessId=$($Process.Id)" |
        Where-Object { $_.ExecutablePath -eq $ffmpeg })
    $started = $Process.StartTime
    $Process.Kill()
    $null = $Process.WaitForExit(3000)
    foreach ($child in $children) {
        $proc = Get-Process -Id $child.ProcessId -ErrorAction SilentlyContinue
        if ($proc -and $proc.Path -eq $ffmpeg -and $proc.StartTime -ge $started) {
            Stop-Process -Id $proc.Id -ErrorAction SilentlyContinue
        }
    }
}

if ($List) { Get-CameraModes; return }
$guard = [IO.File]::Open("$PSScriptRoot\camera.lock",'OpenOrCreate','ReadWrite','None')
$relay = $null
$attempt = 0
$modes = @()
$lastFrame = 0
$stalled = 0
try {
    while (Test-Path -LiteralPath $enabled) {
        try {
            if (!$relay -or $relay.HasExited) {
                if (!$modes.Count -or $attempt -ge $modes.Count) {
                    $modes = @(Get-CameraModes)
                    $attempt = 0
                }
                if (!$modes.Count) { throw 'Front camera unavailable. Retrying.' }
                $relay = Start-CameraRelay $modes[$attempt]
                $stalled = 0
                $lastFrame = 0
            }
            $api = 'http://127.0.0.1:5173/face-api/faceDetectService/cameras'
            $front = (Invoke-RestMethod -Uri $api -TimeoutSec 4).data |
                Where-Object rtspUrl -eq 'rtsp://host.docker.internal:18554/win_cam' | Select-Object -First 1
            $resp = Invoke-RestMethod -Uri "$api/status" -TimeoutSec 4
            $cam = $resp.data | Where-Object cameraId -eq $front.id | Select-Object -First 1
            if ($cam -and $cam.modelConnected) {
                if ($cam.framesCaptured -gt $lastFrame) { $stalled = 0 }
                else { $stalled++ }
                $lastFrame = $cam.framesCaptured
                if ($stalled -ge 5) {
                    Write-CameraEvent 'No new frames. Retrying the next supported mode.'
                    Stop-CameraRelay $relay
                    $relay = $null
                    $attempt++
                }
            }
        } catch { Write-CameraEvent $_.Exception.Message }
        for ($i=0; $i -lt 6 -and (Test-Path -LiteralPath $enabled); $i++) { Start-Sleep -Seconds 1 }
    }
} finally {
    Stop-CameraRelay $relay
    $guard.Dispose()
}
