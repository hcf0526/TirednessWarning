using System;
using System.Text;
using System.Linq;
using System.Threading;
using System.ComponentModel;
using System.Runtime.InteropServices;
using System.Collections.Generic;
using System.IO.Ports;
using Microsoft.Win32;

namespace Headband {
public sealed class Network {
    public string Name {get;set;}
    public int Band, Auth, Signal;
    public bool Enabled { get {return Band==24 && Auth>=0;} }
    public string Security { get {return Auth==3?"WPA3":Auth==2?"WPA2":Auth==0?"开放":"其他加密";} }
    public string Level { get {return "M0,12h3v4h-3z"+(Signal>=25?" M5,8h3v8h-3z":"")+(Signal>=50?" M10,4h3v12h-3z":"")+(Signal>=75?" M15,0h3v16h-3z":"");} }
    public string Detail { get {return Security+"    "+Signal+"%";} }
}
public static class Radio {
    [DllImport("wlanapi")] static extern uint WlanOpenHandle(uint v,IntPtr p,out uint version,out IntPtr h);
    [DllImport("wlanapi")] static extern uint WlanCloseHandle(IntPtr h,IntPtr p);
    [DllImport("wlanapi")] static extern uint WlanEnumInterfaces(IntPtr h,IntPtr p,out IntPtr result);
    [DllImport("wlanapi")] static extern uint WlanScan(IntPtr h,ref Guid id,IntPtr ssid,IntPtr ie,IntPtr p);
    [DllImport("wlanapi")] static extern uint WlanGetNetworkBssList(IntPtr h,ref Guid id,IntPtr ssid,int type,bool secure,IntPtr p,out IntPtr result);
    [DllImport("wlanapi")] static extern void WlanFreeMemory(IntPtr p);
    static readonly IntPtr Z=IntPtr.Zero;
    static void Check(uint code){if(code!=0)throw new Win32Exception((int)code);}
    // Read RSN authentication suites, never infer band or security from names.
    public static int Authentication(byte[] ie,bool secured) {
        if(!secured)return 0;
        for(int i=0;i+2<=ie.Length;){
            int id=ie[i++],size=ie[i++],end=i+size;
            if(end>ie.Length)break;
            if(id==48 && size>=12) {
                int p=i+8+4*BitConverter.ToUInt16(ie,i+6);
                if(p+2>end)break;
                int count=BitConverter.ToUInt16(ie,p);p+=2;
                int mode=-1;
                for(int j=0;j<count && p+4<=end;j++,p+=4){
                    if(ie[p]!=0||ie[p+1]!=15||ie[p+2]!=172)continue;
                    if(ie[p+3]==8||ie[p+3]==9)return 3;
                    if(ie[p+3]==2||ie[p+3]==4||ie[p+3]==6)mode=2;
                }
                return mode;
            }
            i=end;
        }
        return -1;
    }
    public static int Frequency(int khz) {
        return khz>=2400000 && khz<=2500000?24:khz>=4900000 && khz<5925000?50:0;
    }
    static void Read(IntPtr b,List<Network> found) {
        // WLAN_BSS_LIST contains 360-byte entries followed by their information elements.
        int total=Marshal.ReadInt32(b), count=Marshal.ReadInt32(b,4);
        if(count<0||count>(total-8)/360)return;
        for(int i=0;i<count;i++){
            int pos=8+i*360;
            IntPtr e=IntPtr.Add(b,pos);
            int len=Marshal.ReadInt32(e), band=Frequency(Marshal.ReadInt32(e,92));
            if(len<=0||len>32||band==0||Marshal.ReadInt32(e,48)!=1)continue;
            byte[] name=new byte[len];Marshal.Copy(IntPtr.Add(e,4),name,0,len);
            string ssid;
            try { ssid=new UTF8Encoding(false,true).GetString(name); }
            catch(DecoderFallbackException){continue;}
            if(ssid.Any(char.IsControl))continue;
            int size=Marshal.ReadInt32(e,356),off=Marshal.ReadInt32(e,352);
            if(size<0||size>65536||off<0||off>total-pos-size)continue;
            byte[] ie=new byte[size];if(size>0)Marshal.Copy(IntPtr.Add(e,off),ie,0,size);
            found.Add(new Network{Name=ssid,Band=band,Signal=Marshal.ReadInt32(e,60),
                Auth=Authentication(ie,(Marshal.ReadInt16(e,88)&16)!=0)});
        }
    }
    public static Network[] Scan(){
        IntPtr h=Z,list=Z;uint v;
        Check(WlanOpenHandle(2,Z,out v,out h));
        try{
            Check(WlanEnumInterfaces(h,Z,out list));
            int n=Marshal.ReadInt32(list);
            if(n==0)throw new InvalidOperationException("未发现无线网卡，可手动填写网络");
            var ids=new Guid[n];
            for(int i=0;i<n;i++){
                ids[i]=(Guid)Marshal.PtrToStructure(IntPtr.Add(list,8+532*i),typeof(Guid));
                uint rc=WlanScan(h,ref ids[i],Z,Z,Z);
                if(rc==5)Check(rc);
            }
            Thread.Sleep(2800);
            List<Network> res=new List<Network>();
            uint last=0;bool read=false;
            foreach(Guid id in ids){
                var g=id;IntPtr b=Z;
                last=WlanGetNetworkBssList(h,ref g,Z,3,false,Z,out b);
                if(last!=0)continue;
                try{Read(b,res);read=true;}finally{WlanFreeMemory(b);}
            }
            if(!read)Check(last);
            return res.GroupBy(x=>new{x.Band,x.Name}).Select(g=>g.OrderByDescending(x=>x.Signal).First())
                .OrderByDescending(x=>x.Signal).ThenBy(x=>x.Name).ToArray();
        }finally{if(list!=Z)WlanFreeMemory(list);WlanCloseHandle(h,Z);}
    }
}
public sealed class Unit {
    public string Id,Boot,State,Active,Saved,Mode,IP,Op,Result;
    public bool Factory,Ready;
    public static string Hex(string value){
        if(value.Length==0)return "-";
        return BitConverter.ToString(new UTF8Encoding(false,true).GetBytes(value)).Replace("-","");
    }
    static string Decode(string hex) {
        if(hex.Length>64||hex.Length%2!=0)throw new FormatException();
        byte[] a=new byte[hex.Length/2];
        for(int i=0;i<a.Length;i++)a[i]=Convert.ToByte(hex.Substring(i*2,2),16);
        return new UTF8Encoding(false,true).GetString(a);
    }
    public static Unit Parse(string row){
        var f=row.Trim().Split('|');uint boot;
        if(f.Length!=12||f[0]!="EEGNET1"||!System.Text.RegularExpressions.Regex.IsMatch(f[1],@"^eeg-[0-9]{3}$")
           ||!UInt32.TryParse(f[2],out boot)||!(new[]{"ON","OFF","TRY"}).Contains(f[3]))return null;
        try{return new Unit{Id=f[1],Boot=f[2],State=f[3],Active=Decode(f[4]),Saved=Decode(f[5]),
            Mode=f[6],IP=f[7],Op=f[8],Result=f[9],Factory=f[10]=="1",Ready=f[11]=="1"};}
        catch(ArgumentException){return null;}catch(FormatException){return null;}
    }
    public string Command(string op,string mode,int auth,string ssid,string pass){
        if(!Ready)throw new InvalidOperationException("蓝盒存储未就绪");
        if(mode=="R"){
            if(!Factory)throw new InvalidOperationException("蓝盒缺少出厂网络记录");
            return "EEGSET1|"+Boot+"|"+op+"|R|0|-|-";
        }
        var utf=new UTF8Encoding(false,true);
        if(String.IsNullOrEmpty(ssid)||ssid.Any(char.IsControl)||utf.GetByteCount(ssid)>32)
            throw new InvalidOperationException("WiFi 名称需为 1 至 32 字节");
        if(auth!=0 && auth!=2 && auth!=3)throw new InvalidOperationException("请选择个人网络或开放网络");
        if(auth==0)pass="";
        int len=utf.GetByteCount(pass);
        if(auth!=0&&(len<8||len>63||pass.IndexOf('\0')>=0))throw new InvalidOperationException("密码需为 8 至 63 字节");
        return String.Join("|","EEGSET1",Boot,op,mode,auth.ToString(),Hex(ssid),Hex(pass));
    }
    public static string[] Candidates(string[] live) {
        var ports=new List<string>();
        using(var hub=Registry.LocalMachine.OpenSubKey(@"SYSTEM\CurrentControlSet\Enum\USB")){
            if(hub!=null)foreach(string k in hub.GetSubKeyNames().Where(x=>x.StartsWith("VID_303A&PID_1001",StringComparison.OrdinalIgnoreCase))){
                using(var usb=hub.OpenSubKey(k)){
                    if(usb==null)continue;
                    foreach(string child in usb.GetSubKeyNames()){
                        using(var p=usb.OpenSubKey(child+@"\Device Parameters")){
                            var name=p==null?null:p.GetValue("PortName") as string;
                            if(live.Contains(name)&&!ports.Contains(name))ports.Add(name);
                        }
                    }
                }
            }
        }
        return ports.ToArray();
    }
}
}
