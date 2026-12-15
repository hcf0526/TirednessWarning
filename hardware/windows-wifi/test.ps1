param([string]$Exe=(Join-Path $PSScriptRoot 'bin\WiFi管理工具.exe'))
$ErrorActionPreference='Stop'
Add-Type -AssemblyName PresentationFramework
[void][Reflection.Assembly]::LoadFrom((Resolve-Path -LiteralPath $Exe).Path)
$app=[Headband.App]::new()
$w=$app.Create($false)
$body=$w.Content
$body.Measure([Windows.Size]::new(810,624))
$body.Arrange([Windows.Rect]::new(0,0,810,624))
$body.UpdateLayout()
if([Headband.Radio]::Frequency(2412000) -ne 24 -or [Headband.Radio]::Frequency(5180000) -ne 50){throw 'Frequency classification'}
$w.FindName('Ports').ItemsSource=@('自动识别（COM3）','COM3');$w.FindName('Ports').SelectedIndex=0
$m=[Headband.App].GetMethod('Networks',[Reflection.BindingFlags]'Instance,NonPublic')
$lists=[Headband.Network[]]@([Headband.Network]@{Name='XJTU_STU';Band=24;Auth=3;Signal=98},[Headband.Network]@{Name='XJTU_STU_5G';Band=50;Auth=3;Signal=96},[Headband.Network]@{Name='Office_5G';Band=50;Auth=2;Signal=58})
$argsList=[object[]]::new(1);$argsList[0]=$lists;$m.Invoke($app,$argsList)
$w.FindName('Low').SelectedIndex=0
$n=[Headband.App].GetMethod('Draw',[Reflection.BindingFlags]'Instance,NonPublic')
$n.Invoke($app,@([Headband.Unit]::Parse('EEGNET1|eeg-002|2567|ON|584A54555F535455|68616F|S|192.168.31.102|-|OK|1|1')))

$w.FindName("Keep").IsChecked=$true
if ($w.FindName('SSID').Text -ne 'XJTU_STU' -or $w.FindName('Auth').SelectedIndex -ne 1 -or $w.FindName('High').Items[0].Enabled){throw 'WiFi selection failed'}
if ($w.FindName('Saved').Text -ne 'hao' -or $w.FindName('Address').Text -ne '192.168.31.102') {throw 'Status fields failed'}
$body.UpdateLayout()
$hidden=$w.FindName('Pass'); $plain=$w.FindName('Plain')
if($hidden.ActualWidth -lt 200 -or !$hidden.IsEnabled -or $hidden.Visibility -ne 'Visible') {throw 'PasswordBox not ready'}
$passWidth=$hidden.ActualWidth
"Hidden width $passWidth height $($hidden.ActualHeight)"
$hidden.Password='inputTest1'
$mask=[Headband.App].GetMethod('Mask',[Reflection.BindingFlags]'Instance,NonPublic')
$mask.Invoke($app,@($false))
$body.UpdateLayout()
if($plain.Text -cne 'inputTest1' -or $plain.ActualWidth -ne $passWidth) {throw 'show failed'}
$plain.Text+='x'
$mask.Invoke($app,@($true))
$body.UpdateLayout()
if($hidden.Password -cne 'inputTest1x' -or $hidden.ActualWidth -ne $passWidth -or $plain.Text -ne ''){throw 'hide failed'}
$hidden.Clear()
'Visibility toggle, masked input and width OK'
$w.FindName('Reset').IsChecked=$true
if ($hidden.IsEnabled -or $w.FindName('Submit').Content -ne '确定') {throw 'Mode switching failed'}
$w.Close()
