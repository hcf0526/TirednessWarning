param([string]$OutputDirectory = (Join-Path $PSScriptRoot 'bin'))
$ErrorActionPreference='Stop'
$fx=Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319'
if (!(Test-Path -LiteralPath "$fx\csc.exe")) { $fx=Join-Path $env:WINDIR 'Microsoft.NET\Framework\v4.0.30319' }
$dest=New-Item -ItemType Directory -Path $OutputDirectory -Force
$exe=Join-Path $dest.FullName 'WiFi管理工具.exe'
Push-Location -LiteralPath $PSScriptRoot
try {
    & "$fx\csc.exe" /nologo /target:winexe /optimize+ /platform:anycpu /codepage:65001 "/out:$exe" /win32icon:BlueBox.ico /resource:Main.xaml,Main.xaml "/r:$fx\WPF\PresentationFramework.dll" "/r:$fx\WPF\PresentationCore.dll" "/r:$fx\WPF\WindowsBase.dll" "/r:$fx\System.Xaml.dll" App.cs Radio.cs
    if ($LASTEXITCODE) {throw "Compilation failed $LASTEXITCODE"}
    Get-Item -LiteralPath $exe | Select-Object FullName,Length
}finally{Pop-Location}
