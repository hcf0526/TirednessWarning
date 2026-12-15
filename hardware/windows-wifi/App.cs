using System;
using System.Linq;
using System.IO;
using System.IO.Ports;
using System.Threading;
using System.Threading.Tasks;
using System.Text;
using System.Reflection;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Threading;
using System.Windows.Markup;
using System.Windows.Shapes;

namespace Headband {
public class App {
    Window w;
    ComboBox ports,auth;
    Button submit,refresh,eye;
    TextBox ssid,plain;
    PasswordBox pass;
    ListBox low,high;
    RadioButton once,keep,reset;
    readonly DispatcherTimer timer=new DispatcherTimer();
    bool updating,scanning,choosing,closed;
    string lastList="",pending,which,operationBoot;
    DateTime began,seen,nextScan,opened;
    SerialPort serial;
    string buffer="";
    Unit unit;
    Network[] found=new Network[0];
    T C<T>(string name) where T:FrameworkElement {return (T)w.FindName(name);}
    TextBlock Text(string name){return C<TextBlock>(name);}
    Brush Color(string hex){return (Brush)new BrushConverter().ConvertFromString(hex);}
    void Note(string msg){
        Text("Result").Visibility=String.IsNullOrEmpty(msg)?Visibility.Collapsed:Visibility.Visible;
        Text("Result").Text=msg;
    }
    void ClearPass(){pass.Clear();plain.Clear();Mask(true);}
    void Mask(bool hide){
        if(hide&&plain.Visibility==Visibility.Visible&&pass.Password!=plain.Text)pass.Password=plain.Text;
        if(!hide){plain.Text=pass.Password;pass.Clear();}
        if(hide)plain.Clear();
        plain.Visibility=hide?Visibility.Collapsed:Visibility.Visible;
        pass.Visibility=hide?Visibility.Visible:Visibility.Collapsed;
        eye.Content=hide?"显示":"隐藏";
    }
    void Access(){
        bool busy=pending!=null;
        bool resetting=reset.IsChecked==true;
        ports.IsEnabled=low.IsEnabled=C<StackPanel>("Modes").IsEnabled=!busy;
        C<StackPanel>("Fields").IsEnabled=!busy&&!resetting;
        C<Border>("PasswordFrame").IsEnabled=auth.SelectedIndex!=2;
        submit.Content="确定";
        submit.Background=Color(resetting?"#FFCEB8":"#8BCBFA");
        submit.IsEnabled=!busy&&unit!=null&&unit.Ready&&unit.State!="TRY"&&
            (resetting?unit.Factory:ssid.Text.Length>0);
    }
    void Draw(Unit u){
        bool first=unit==null||u.Boot!=unit.Boot;
        unit=u;seen=DateTime.UtcNow;
        Text("UsbState").Text="已接入";
        Text("WifiState").Text=u.State=="TRY"?"联网中":u.State=="ON"?"已联网":"未联网";
        C<Ellipse>("WifiLight").Fill=Color(u.State=="ON"?"#008362":u.State=="TRY"?"#CC8300":"#8193A1");
        C<Ellipse>("Light").Fill=Color("#008362");
        Text("Current").Text=u.Active;
        Text("Saved").Text=u.Saved;
        Text("Current").ToolTip=u.Active;Text("Saved").ToolTip=u.Saved;
        Text("Address").Text=u.State=="ON"?u.IP:"—";
        if(first&&pending==null)Note(u.Ready?"":"存储异常");
        if(pending!=null && operationBoot!=u.Boot){pending=null;Note("已重启");}
        if(pending!=null&&pending==u.Op&&u.Result!="WAIT"){
            pending=null;
            if(u.Result=="OK"&&u.State=="ON"){
                Note(which=="P"?"已保存":"已联网");
            }else if(u.Result=="RESET"){
                Note("已恢复");
            }else{
                Note(u.Result=="STORAGE"?"保存失败":u.Result=="FAILED"?
                    "联网失败":"配置失败");
            }
        }
        Access();
    }
    void Drop(string hint){
        if(serial!=null){try{serial.Dispose();}catch{}serial=null;}
        if(unit!=null||pending!=null)ClearPass();
        pending=null;unit=null;buffer="";
        Text("UsbState").Text=hint;
        Text("WifiState").Text="未知";
        C<Ellipse>("WifiLight").Fill=Color("#80909C");
        C<Ellipse>("Light").Fill=Color("#80909C");
        foreach(var id in new[]{"Current","Saved","Address"}){Text(id).Text="—";Text(id).ToolTip=null;}
        Note("");
        Access();
    }
    void Tick(){
        var now=DateTime.UtcNow;
        if(now>=nextScan&&!scanning&&pending==null)Scan();
        try{
            var live=SerialPort.GetPortNames().Distinct().OrderBy(x=>x).ToArray();
            var candidates=Unit.Candidates(live);
            string auto=candidates.Length==1?"自动识别（"+candidates[0]+"）":"自动识别";
            string list=auto+","+String.Join(",",live);
            if(lastList!=list){
                updating=true;
                string chosen=ports.SelectedItem as string;
                ports.ItemsSource=new[]{auto}.Concat(live).ToArray();
                ports.SelectedItem=live.Contains(chosen)?chosen:auto;
                lastList=list;updating=false;
            }
            string target=ports.SelectedIndex>0?(string)ports.SelectedItem:null;
            if(target==null){
                if(candidates.Length==1)target=candidates[0];
                if(candidates.Length>1){Drop("选择串口");return;}
            }
            if(serial!=null&&(!live.Contains(serial.PortName)||serial.PortName!=target))Drop("未接入");
            if(target==null){if(Text("UsbState").Text!="未接入")Drop("未接入");return;}
            if(serial==null){
                serial=new SerialPort(target,115200){DtrEnable=false,RtsEnable=false,WriteTimeout=600,ReadTimeout=200};
                serial.Open();opened=now;serial.DiscardInBuffer();
                Text("UsbState").Text="识别中";
                Note("");
            }
            if(serial.BytesToRead>0){
                buffer+=serial.ReadExisting();
                int k;
                while((k=buffer.IndexOf('\n'))>=0){
                    string row=buffer.Substring(0,k);buffer=buffer.Substring(k+1);
                    Unit parsed=Unit.Parse(row);
                    if(parsed!=null)Draw(parsed);
                }
                if(buffer.Length>2048)buffer="";
            }
            if(unit!=null&&(now-seen).TotalSeconds>6){Drop("响应超时");return;}
            if(unit==null&&(now-opened).TotalSeconds>12){
                Text("UsbState").Text="未识别";
                Note("未识别");
            }
            if(pending!=null&&(now-began).TotalSeconds>34){
                pending=null;Note("操作超时");Access();
            }
        }catch(UnauthorizedAccessException){Drop("串口占用");Note("串口占用");}
         catch(Exception){Drop("未接入");}
    }
    void Send(){
        if(pending!=null||unit==null||serial==null||unit.State=="TRY")return;
        var target=unit;
        which=reset.IsChecked==true?"R":keep.IsChecked==true?"P":"S";
        string op=Guid.NewGuid().ToString("N").Substring(0,8);
        string data=null;
        try{
            if(which!="R" && found.Any(n=>n.Name==ssid.Text&&n.Band==50)&&!found.Any(n=>n.Name==ssid.Text&&n.Band==24))
                throw new InvalidOperationException("当前只发现该网络的 5 GHz 信号，请选用 2.4 GHz");
            if(which!="R" && found.Any(n=>n.Name==ssid.Text&&n.Band==24&&n.Auth<0))
                throw new InvalidOperationException("请选择 WPA2 或 WPA3 个人网络");
            data=target.Command(op,which,new[]{2,3,0}[auth.SelectedIndex],ssid.Text,plain.IsVisible?plain.Text:pass.Password);
            if(which=="R"&&MessageBox.Show(w,"将清除蓝盒的永久设置并恢复原厂网络 hao。继续吗？","恢复初始设置",MessageBoxButton.YesNo,MessageBoxImage.Warning,MessageBoxResult.No)!=MessageBoxResult.Yes)return;
            if(which=="P"&&MessageBox.Show(w,"联网成功后，蓝盒的永久网络将从 "+target.Saved+" 改为 "+ssid.Text+"。继续吗？","永久使用",MessageBoxButton.YesNo,MessageBoxImage.Question,MessageBoxResult.No)!=MessageBoxResult.Yes)return;
            if(unit==null||unit.Id!=target.Id||unit.Boot!=target.Boot||serial==null||(DateTime.UtcNow-seen).TotalSeconds>5)
                throw new InvalidOperationException("设备变化");
            pending=op;operationBoot=target.Boot;began=DateTime.UtcNow;
            serial.WriteLine(data);
            ClearPass();Note("配置中");
        }catch(InvalidOperationException ex){pending=null;Note(ex.Message);}
         catch(Exception){pending=null;Note("发送失败");}
        finally{data=null;Access();}
    }
    void Pick(Network n){
        if(n==null||!n.Enabled)return;
        if(ssid.Text!=n.Name)ClearPass();
        choosing=true;
        ssid.Text=n.Name;auth.SelectedIndex=n.Auth==3?1:n.Auth==2?0:2;
        choosing=false;
        if(reset.IsChecked==true)once.IsChecked=true;
        Access();
    }
    void Networks(Network[] all){
        found=all;
        var a=all.Where(x=>x.Band==24).ToArray();
        var b=all.Where(x=>x.Band==50).ToArray();
        choosing=true;low.ItemsSource=a;high.ItemsSource=b;
        low.SelectedItem=a.FirstOrDefault(x=>x.Name==ssid.Text&&x.Enabled);choosing=false;
        Text("EmptyLow").Visibility=a.Length==0?Visibility.Visible:Visibility.Collapsed;
        Text("EmptyHigh").Visibility=b.Length==0?Visibility.Visible:Visibility.Collapsed;
        Text("EmptyLow").Text="暂无 2.4 GHz 网络";Text("EmptyHigh").Text="暂无 5 GHz 网络";
        Text("ScanStatus").Text="上次扫描    "+DateTime.Now.ToString("HH:mm:ss");
    }
    async void Scan(){
        if(scanning||closed)return;
        scanning=true;refresh.IsEnabled=false;Text("ScanStatus").Text="扫描中";
        try{
            Network[] all=await Task.Run(()=>Radio.Scan());
            if(!closed)Networks(all);
        }catch(Exception ex){
            var native=ex as System.ComponentModel.Win32Exception;
            Networks(new Network[0]);
            Text("ScanStatus").Text=native!=null&&native.NativeErrorCode==5?"请在 Windows 隐私设置中允许位置访问，可手动填入网络。":"扫描失败，请开启无线网卡或手动填写网络。";
        }finally{scanning=false;refresh.IsEnabled=true;refresh.Content="刷新";nextScan=DateTime.UtcNow.AddSeconds(30);}
    }
    public Window Create(bool run){
        using(var stream=Assembly.GetExecutingAssembly().GetManifestResourceStream("Main.xaml"))
            w=(Window)XamlReader.Load(stream);
        w.Width=Math.Min(w.Width,SystemParameters.WorkArea.Width-16);
        w.Height=Math.Min(w.Height,SystemParameters.WorkArea.Height-12);
        ports=C<ComboBox>("Ports");auth=C<ComboBox>("Auth");
        submit=C<Button>("Submit");refresh=C<Button>("Refresh");eye=C<Button>("Eye");
        ssid=C<TextBox>("SSID");plain=C<TextBox>("Plain");pass=C<PasswordBox>("Pass");
        low=C<ListBox>("Low");high=C<ListBox>("High");
        once=C<RadioButton>("Once");keep=C<RadioButton>("Keep");reset=C<RadioButton>("Reset");
        ports.SelectionChanged+=(s,e)=>{if(!updating)Drop("未接入");};
        low.SelectionChanged+=(s,e)=>{if(!choosing)Pick(low.SelectedItem as Network);};
        ssid.TextChanged+=(s,e)=>{if(!choosing){low.SelectedIndex=-1;ClearPass();}Access();};
        auth.SelectionChanged+=(s,e)=>{if(auth.SelectedIndex==2)ClearPass();Access();};
        foreach(var b in new[]{once,keep,reset})b.Checked+=(s,e)=>{if(reset.IsChecked==true)ClearPass();Access();};
        eye.Click+=(s,e)=>{
            bool hide=plain.Visibility==Visibility.Visible;
            Mask(hide);
            if(hide)pass.Focus();
            else {plain.Focus();plain.CaretIndex=plain.Text.Length;}
        };
        w.Deactivated+=(s,e)=>{if(plain.Visibility==Visibility.Visible)Mask(true);};
        submit.Click+=(s,e)=>Send();
        refresh.Click+=(s,e)=>Scan();
        timer.Interval=TimeSpan.FromMilliseconds(450);timer.Tick+=(s,e)=>Tick();
        w.Loaded+=(s,e)=>{if(run){Tick();timer.Start();}};
        w.Closed+=(s,e)=>{closed=true;timer.Stop();Drop("");ClearPass();};
        return w;
    }
    [STAThread] public static void Main(){
        bool owner;
        using(var one=new Mutex(true,@"Local\TirednessWarning.EEGNet",out owner)){
            if(!owner){MessageBox.Show("WiFi管理工具已在运行。","WiFi管理工具");return;}
            try{var application=new Application();application.Run(new App().Create(true));}
            catch(Exception){MessageBox.Show("启动失败，请确认系统已安装 .NET Framework 4.8。","WiFi管理工具");}
        }
    }
}
}
