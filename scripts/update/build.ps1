param(
    [string]$UpdateName = ("TirednessWarning-Update-" + (Get-Date -Format "yyyyMMdd")),
    [string]$JavaHome = $env:JAVA_HOME,
    [string]$PythonExe = "",
    [switch]$SkipBuild,
    [switch]$SkipWheelDownload
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$Root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$UpdateDir = Join-Path $Root $UpdateName
$ZipPath = Join-Path $Root ($UpdateName + ".zip")

function Ensure-Directory {
    param([string]$Path)
    New-Item -ItemType Directory -Force -Path $Path | Out-Null
}

function Assert-Path {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) {
        throw "Required path is missing: $Path"
    }
}

function Archive-ExistingPath {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) {
        return
    }
    $stamp = Get-Date -Format "yyyyMMdd-HHmmss"
    $archive = $Path + ".archived-" + $stamp
    $index = 1
    while (Test-Path -LiteralPath $archive) {
        $archive = $Path + ".archived-" + $stamp + "-" + $index
        $index += 1
    }
    Move-Item -LiteralPath $Path -Destination $archive
    Write-Host ("Archived existing output to {0}" -f $archive)
}

function Copy-UpdatePath {
    param([string]$SourceRelative, [string]$DestinationRelative)
    $source = Join-Path $Root $SourceRelative
    $destination = Join-Path $UpdateDir $DestinationRelative
    Assert-Path $source
    Ensure-Directory (Split-Path -Parent $destination)
    if (Test-Path -LiteralPath $source -PathType Container) {
        & robocopy.exe $source $destination /E /R:2 /W:1 /XJ /NFL /NDL /NJH /NJS /NP /XD .pio .cache __pycache__ /XF wifi_config.h
        if ($LASTEXITCODE -ge 8) { throw "Directory copy failed: $source ($LASTEXITCODE)" }
    } else {
        Copy-Item -LiteralPath $source -Destination $destination -Force
    }
}

if (-not $SkipBuild) {
    if (-not $JavaHome) { $JavaHome = Split-Path -Parent (Split-Path -Parent (Get-Command java.exe -ErrorAction Stop).Source) }
    Assert-Path (Join-Path $JavaHome "bin\java.exe")
    $env:JAVA_HOME = $JavaHome
    $env:Path = (Join-Path $JavaHome "bin") + ";" + $env:Path

    Push-Location (Join-Path $Root "src\backend")
    try {
        & mvn.cmd -pl face-service -am clean package -DskipTests
        if ($LASTEXITCODE -ne 0) { throw "Java build failed." }
    } finally {
        Pop-Location
    }

    Push-Location (Join-Path $Root "src\frontend")
    try {
        & npm.cmd test
        if ($LASTEXITCODE -ne 0) { throw "Frontend tests failed." }
        & npm.cmd run build
        if ($LASTEXITCODE -ne 0) { throw "Frontend build failed." }
    } finally {
        Pop-Location
    }
}

Archive-ExistingPath $UpdateDir
Archive-ExistingPath $ZipPath

Ensure-Directory $UpdateDir
Copy-UpdatePath "src\backend\face-service\target\face-service-0.0.1-SNAPSHOT-exec.jar" "apps\face-service\face-service.jar"
Copy-UpdatePath "src\vision\server.py" "apps\face-python\websocket_server.py"
Copy-UpdatePath "src\vision\emotion.py" "apps\face-python\emotion.py"
Copy-UpdatePath "src\vision\models\yawn_model_80_lite.onnx" "apps\face-python\models\yawn_model_80_lite.onnx"
Copy-UpdatePath "src\eeg\server.py" "apps\eeg-python\EEG_0417.py"
Copy-UpdatePath "src\eeg\config\eeg-devices.json" "config\eeg-devices.json"
Copy-UpdatePath "src\frontend\dist" "apps\front\dist"
Copy-UpdatePath "scripts\deploy\check-env.ps1" "check-env.ps1"
Copy-UpdatePath "scripts\deploy\start.ps1" "start-all.ps1"
Copy-UpdatePath "scripts\deploy\stop.ps1" "stop-all.ps1"
Copy-UpdatePath "scripts\update\install.ps1" "update.ps1"
Copy-UpdatePath "scripts\update\merge-python-config.py" "tools\merge-python-config.py"
Copy-UpdatePath "docs\deployment\README-incremental-update.md" "README.md"
Copy-UpdatePath "src\firmware" "hardware\esp32-c3-eeg-wifi"

$wheelDir = Join-Path $UpdateDir "wheels"
Ensure-Directory $wheelDir
if (-not $SkipWheelDownload) {
    if (-not $PythonExe) { $PythonExe = (Get-Command python.exe -ErrorAction Stop).Source }
    Assert-Path $PythonExe
    & $PythonExe -m pip download `
        --dest $wheelDir `
        --only-binary=:all: `
        --platform win_amd64 `
        --python-version 310 `
        --implementation cp `
        --abi cp310 `
        "onnxruntime==1.22.0"
    if ($LASTEXITCODE -ne 0) {
        throw "Could not download offline Python wheels."
    }
}

$manifestPath = Join-Path $UpdateDir "SHA256SUMS.txt"
Get-ChildItem -LiteralPath $UpdateDir -Recurse -File |
    Where-Object { $_.FullName -ne $manifestPath } |
    Sort-Object FullName |
    ForEach-Object {
        $relative = $_.FullName.Substring($UpdateDir.Length + 1).Replace("\", "/")
        $hash = (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
        "{0}  {1}" -f $hash, $relative
    } | Set-Content -LiteralPath $manifestPath -Encoding ASCII

Compress-Archive -LiteralPath $UpdateDir -DestinationPath $ZipPath -CompressionLevel Optimal
Write-Host ("Incremental update directory: {0}" -f $UpdateDir)
Write-Host ("Incremental update ZIP: {0}" -f $ZipPath)
