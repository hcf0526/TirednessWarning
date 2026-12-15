param(
    [Parameter(Mandatory=$true)][ValidateSet('Start','Stop','Restart')][string]$Action,
    [switch]$Background
)
$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
$project = Join-Path $env:USERPROFILE 'Github\TirednessWarning'
$dd = Join-Path $env:LOCALAPPDATA 'Programs\DockerDesktop'
if (!(Test-Path -LiteralPath "$dd\resources\bin\docker.exe")) { $dd=Join-Path $env:ProgramFiles 'Docker\Docker' }
$cli = Join-Path $dd 'resources\bin\docker.exe'
$env:Path = (Split-Path $cli) + ';' + $env:Path
$env:DOCKER_HOST = 'npipe:////./pipe/dockerDesktopLinuxEngine'
Remove-Item Env:DOCKER_CONTEXT -ErrorAction SilentlyContinue
$homeUrl = 'http://127.0.0.1:5173/'
$adminUrl = $homeUrl + 'manage/device'
$cameraFlag = Join-Path $PSScriptRoot 'camera.on'
$logPath = Join-Path $PSScriptRoot 'website.log'
$compose = @('compose','--progress','plain','-p','tirednesswarning','-f',"$project\compose.yaml",'-f',"$PSScriptRoot\restart.yaml")
if ((Test-Path "$PSScriptRoot\camera-support.jar") -and (Test-Path "$PSScriptRoot\camera-update.yaml")) {
    $compose += @('-f',"$PSScriptRoot\camera-update.yaml")
}
$guard = $null
$code = 0
function Write-WebsiteStatus([string]$Message) {
    Write-Host $Message
    Add-Content -LiteralPath $logPath -Value ("$(Get-Date -Format s)  $Message") -Encoding UTF8
}
function Test-LocalDocker {
    $check = Start-Process -FilePath $cli -ArgumentList 'version --format "{{.Server.Version}}"' -WindowStyle Hidden -PassThru
    if (!$check.WaitForExit(7000)) {
        try { $check.Kill() } catch {}
        return $false
    }
    return ($check.ExitCode -eq 0)
}
function Set-DockerQuietStart {
    $settings = Join-Path $env:APPDATA 'Docker\settings-store.json'
    if (Test-Path -LiteralPath $settings) {
        $raw = [IO.File]::ReadAllText($settings)
        $cfg = $raw | ConvertFrom-Json
        if ($cfg.OpenUIOnStartupDisabled -ne $true -or $cfg.AutoStart -ne $false) {
            $cfg | Add-Member -NotePropertyName OpenUIOnStartupDisabled -NotePropertyValue $true -Force
            $cfg | Add-Member -NotePropertyName AutoStart -NotePropertyValue $false -Force
            $json = $cfg | ConvertTo-Json -Depth 80
            $null = $json | ConvertFrom-Json
            [IO.File]::WriteAllText("$settings.tw", $json, [Text.UTF8Encoding]::new($false))
            [IO.File]::Replace("$settings.tw",$settings,"$settings.tw.bak")
        }
    }
}
function Start-FrontCamera {
    Set-Content -LiteralPath $cameraFlag -Encoding ASCII -Value 'enabled'
    Start-ScheduledTask -TaskName 'TirednessWarning-Camera'
}
function Register-FrontCamera {
    $uri = $homeUrl + 'face-api/faceDetectService/cameras'
    $current = Invoke-RestMethod -Uri $uri -TimeoutSec 5
    if ($current.code -ne 0) { throw '摄像头列表读取失败' }
    if (@($current.data | Where-Object { $_ }).Count -eq 0) {
        $data = @{id='win_cam'; name='本机前置摄像头'; sourceType='rtsp'; deviceIndex=0;
            rtspUrl='rtsp://host.docker.internal:18554/win_cam'; streamName='win_cam'} | ConvertTo-Json -Compress
        $saved=Invoke-RestMethod -Method Post -Uri $uri -ContentType 'application/json; charset=utf-8' -Body ([Text.Encoding]::UTF8.GetBytes($data)) -TimeoutSec 18
        if ($saved.code -ne 0) {throw '摄像头添加失败'}
    }
}
function Invoke-WebsiteDocker([string[]]$Arguments) {
    $old = $ErrorActionPreference
    try {
        $ErrorActionPreference='Continue'
        & $cli @Arguments 2>&1 | ForEach-Object { Write-WebsiteStatus "$_" }
        $rc = $LASTEXITCODE
    } finally { $ErrorActionPreference = $old }
    if ($rc -ne 0) { throw "Docker 执行失败，退出码 $rc。请查看 $logPath" }
}
try {
    $deadline=(Get-Date).AddMinutes(10)
    while (!$guard) {
        try { $guard=[IO.File]::Open("$PSScriptRoot\website.lock",'OpenOrCreate','ReadWrite','None') }
        catch [IO.IOException] {
            if((Get-Date) -gt $deadline) {throw '网站操作超时，请稍后重试。'}
            Start-Sleep -Seconds 2
        }
    }
    if ((Test-Path -LiteralPath $logPath) -and (Get-Item -LiteralPath $logPath).Length -gt 1MB) {
        Clear-Content -LiteralPath $logPath
    }
    Set-Location -LiteralPath $project
    Write-WebsiteStatus "TirednessWarning  $Action"
    if ($Action -eq 'Stop' -and (Test-Path -LiteralPath $cameraFlag)) { Remove-Item -LiteralPath $cameraFlag }
    if (!(Test-Path -LiteralPath $cli)) {throw '找不到 Docker Desktop。'}
    if (!(Test-LocalDocker)) {
        $desktop = Get-Process -Name 'Docker Desktop','com.docker.backend' -ErrorAction SilentlyContinue
        if (!$desktop -and $Action -eq 'Stop') {
            Write-WebsiteStatus 'Docker 已关闭，网站已停止。'
            exit 0
        }
        Write-WebsiteStatus '正在等待 Docker 引擎。首次使用时请完成 Docker Desktop 窗口中的提示。'
        if (!$desktop) {
            Set-DockerQuietStart
            Start-Process -FilePath $cli -ArgumentList 'desktop start --detach' -WindowStyle Hidden
        }
        $deadline=(Get-Date).AddMinutes(6)
        do {
            Start-Sleep -Seconds 3
            if((Get-Date) -gt $deadline) { throw 'Docker 引擎启动超时。请查看 Docker Desktop 的提示，完成后双击桌面上的启动。' }
        } until (Test-LocalDocker)
    }
    if ($Action -eq 'Stop' -or $Action -eq 'Restart') {
        Write-WebsiteStatus '正在停止网站。'
        Invoke-WebsiteDocker ($compose + @('stop','--timeout','20'))
        Write-WebsiteStatus '网站已停止。'
    }
    if ($Action -ne 'Stop') {
        try { Start-FrontCamera } catch { Write-WebsiteStatus ("前摄启动失败  " + $_.Exception.Message) }
        $install = Join-Path $PSScriptRoot 'Install'
        $offline = @{'backend.tar'='E50AC39A5C0B6518657D39E23A0AE29C1379724586BF77DF724378A83F39D90D'; 'web.tar'='A0E54629A150316B95C8144116F7676343915E071898300A5D396040B9E31BD6'}
        foreach($file in 'backend.tar','web.tar') {
            $path = Join-Path $install $file
            if(Test-Path -LiteralPath $path) {
                Write-WebsiteStatus "正在导入离线镜像 $file"
                if ((Get-FileHash -LiteralPath $path).Hash -ne $offline[$file]) {throw "镜像校验失败 $file"}
                Invoke-WebsiteDocker @('image','load','--input',$path)
            }
        }
        Write-WebsiteStatus '正在启动网站，等待后端服务就绪。'
        Invoke-WebsiteDocker ($compose + @('up','-d','--no-build','--no-recreate','--pull','never','--wait','--wait-timeout','200'))
        $deadline=(Get-Date).AddSeconds(45)
        foreach ($uri in @($homeUrl,($homeUrl+'face-api/faceDetectService/cameras'),($homeUrl+'eeg/health'))) {
            do {
                $ok = $false
                try {
                    $request=[Net.HttpWebRequest]::Create($uri)
                    $request.Proxy=$null
                    $request.Timeout=5000
                    $response=$request.GetResponse()
                    try { $ok = [int]$response.StatusCode -eq 200 }
                    finally { $response.Close() }
                } catch { if ($_.Exception.Response) { $_.Exception.Response.Close() } }
                if (!$ok) {
                    if ((Get-Date) -gt $deadline) {throw "服务检查超时 $uri"}
                    Start-Sleep -Seconds 2
                }
            } until ($ok)
        }
        try { Register-FrontCamera } catch { Write-WebsiteStatus ("摄像头配置失败  " + $_.Exception.Message) }
        Write-WebsiteStatus "网站已启动 $homeUrl"
        if ((Test-Path -LiteralPath $install) -and (Resolve-Path -LiteralPath $install).Path -eq "$env:LOCALAPPDATA\TirednessWarning\Install") {
            foreach($file in $offline.Keys) {
                $path=Join-Path $install $file
                if(Test-Path -LiteralPath $path -PathType Leaf) { Remove-Item -LiteralPath $path -ErrorAction SilentlyContinue }
            }
            if (!(Get-ChildItem -LiteralPath $install -Force)) {Remove-Item -LiteralPath $install -ErrorAction SilentlyContinue}
        }
        if ($env:TW_HEADLESS -ne '1') {
            $url = if ($Background) { $adminUrl } else { $homeUrl }
            Start-Process -FilePath $url
            Write-WebsiteStatus "已打开 $url"
        }
    }
} catch {
    $code=1
    Write-WebsiteStatus ("操作失败  " + $_.Exception.Message)
} finally {
    if ($guard) { $guard.Dispose() }
}
exit $code
