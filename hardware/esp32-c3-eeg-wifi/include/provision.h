#pragma once
#include <esp_wifi.h>
#include <nvs.h>
#include <mbedtls/platform_util.h>

// On this hardware the SDK's factory STA profile stays intact. All driver
// changes use RAM. The only custom persistent value is one atomic NVS blob.
namespace provision {
struct Profile {
  char ssid[33], password[64];
  uint8_t auth;
};
static Profile factory{}, saved{}, active{}, pending{};
static bool available=false, factoryReady=false, custom=false, testing=false, joining=false;
static char intent='D', pendingAction=0, request[9]="-", result[18]="IDLE";
static uint32_t deadline=0, retry=0, report=0;
static nvs_handle_t handle=0;
static char rx[240];
static size_t used=0;
static bool discard=false;
static uint32_t lastByte=0;
static bool due(uint32_t target) { return (int32_t)(millis()-target)>=0; }
static int digit(char c){
  if(c>='0'&&c<='9')return c-'0';
  if(c>='A'&&c<='F')return c-'A'+10;
  if(c>='a'&&c<='f')return c-'a'+10;
  return -1;
}
static bool decode(char* dest,size_t cap,const char *in) {
  if(!strcmp(in,"-"))return true;
  size_t n=strlen(in);
  if((n&1)||n/2>=cap)return false;
  for(size_t i=0;i<n;i+=2) {
    int a=digit(in[i]),b=digit(in[i+1]);
    if(a<0||b<0||!(a|b))return false;
    dest[i/2]=(char)(a*16+b);
  }
  return true;
}
static String hexName(const char* s) {
  const char* alphabet="0123456789ABCDEF";
  String v; v.reserve(64);
  while(*s){uint8_t c=*s++;v+=alphabet[c>>4];v+=alphabet[c&15];}
  return v;
}
static bool valid(const Profile& p) {
  size_t n=strnlen(p.ssid,sizeof(p.ssid)),m=strnlen(p.password,sizeof(p.password));
  return n>0 && n<=32 && ((!p.auth&&!m)||((p.auth==2||p.auth==3)&&m>=8&&m<=63));
}
static bool online(){
  return WiFi.status()==WL_CONNECTED && (uint32_t)WiFi.localIP()!=0;
}
static void say(){
  const Profile& target=testing?pending:active;
  String ip=online()?WiFi.localIP().toString():"-";
  Serial.printf("EEGNET1|%s|%lu|%s|%s|%s|%c|%s|%s|%s|%d|%d\n",EEG_DEVICE_ID,
    (unsigned long)bootId,testing?"TRY":online()?"ON":"OFF",hexName(target.ssid).c_str(),
    hexName(saved.ssid).c_str(),intent,ip.c_str(),request,result,factoryReady,available);
  report=millis()+1200;
}
static void schedule(){
  if(httpStarted){server.stop();httpStarted=false;}
  esp_wifi_disconnect();
  joining=true; retry=millis()+350;
}
static void connect(const Profile& p) {
  if(!valid(p))return;
  wifi_config_t c{};
  memcpy(c.sta.ssid,p.ssid,strlen(p.ssid));
  memcpy(c.sta.password,p.password,strlen(p.password));
  c.sta.threshold.authmode=p.auth==3?WIFI_AUTH_WPA3_PSK:p.auth==2?WIFI_AUTH_WPA2_PSK:WIFI_AUTH_OPEN;
  c.sta.pmf_cfg.capable=true;
  c.sta.pmf_cfg.required=(p.auth==3);
  c.sta.sae_pwe_h2e=WPA3_SAE_PWE_BOTH;
  esp_err_t rc=esp_wifi_set_config(WIFI_IF_STA,&c);
  mbedtls_platform_zeroize(&c,sizeof(c));
  if(rc==ESP_OK){esp_wifi_connect();joining=false;}
  retry=millis()+5500;
}
static void finish(const char* outcome){
  testing=false;report=0;
  strlcpy(result,outcome,sizeof(result));
  mbedtls_platform_zeroize(&pending,sizeof(pending));
}
static void command(){
  // EEGSET1|boot|8 hex operation id|S/P/R|0/2/3|SSID hex|password hex or -
  char *cur=rx,*f[7];
  for(int i=0;i<7;i++)if(!(f[i]=strsep(&cur,"|")))return;
  if(cur||testing||strcmp(f[0],"EEGSET1")||String(bootId)!=f[1]||strlen(f[2])!=8)return;
  for(int i=0;i<8;i++)if(digit(f[2][i])<0)return;
  if(!strcmp(f[2],request)){report=0;return;}
  strlcpy(request,f[2],sizeof(request));
  if(!available){finish("STORAGE");return;}
  if(!strcmp(f[3],"R")&&!strcmp(f[4],"0")&&!strcmp(f[5],"-")&&!strcmp(f[6],"-")){
    if(!factoryReady){finish("NO_FACTORY");return;}
    esp_err_t rc=nvs_erase_key(handle,"saved");
    if((rc!=ESP_OK&&rc!=ESP_ERR_NVS_NOT_FOUND)||nvs_commit(handle)!=ESP_OK){finish("STORAGE");return;}
    custom=false;active=saved=factory;intent='D';schedule();finish("RESET");return;
  }
  if((strcmp(f[3],"P")&&strcmp(f[3],"S"))||strlen(f[4])!=1){finish("INVALID");return;}
  pending.auth=f[4][0]-'0';
  if(!decode(pending.ssid,sizeof(pending.ssid),f[5])||
     !decode(pending.password,sizeof(pending.password),f[6])||!valid(pending)){
    finish("INVALID");return;
  }
  pendingAction=f[3][0];testing=true;deadline=millis()+26000;
  strcpy(result,"WAIT");report=0;schedule();
}
static void receive(){
  if(used && millis()-lastByte>2000){mbedtls_platform_zeroize(rx,sizeof(rx));used=0;discard=false;}
  for(int i=0;i<260&&Serial.available();i++){
    int c=Serial.read();lastByte=millis();
    if(c=='\r')continue;
    if(c=='\n'){
      if(!discard&&used){rx[used]=0;command();}
      mbedtls_platform_zeroize(rx,sizeof(rx));used=0;discard=false;
    }else if(c<=0||used>=sizeof(rx)-1)discard=true;
    else rx[used++]=c;
  }
}
static void begin(){
  WiFi.persistent(true);
  if(!WiFi.mode(WIFI_STA))return;
  WiFi.setAutoReconnect(false);WiFi.setSleep(false);
  wifi_config_t original{};
  bool initial=esp_wifi_get_config(WIFI_IF_STA,&original)==ESP_OK;
  strlcpy(factory.ssid,"hao",sizeof(factory.ssid));
  if(initial&&!memcmp(original.sta.ssid,"hao",4)){
    memcpy(factory.password,original.sta.password,sizeof(factory.password));
    factory.auth=original.sta.threshold.authmode==WIFI_AUTH_WPA3_PSK?3:2;
    factoryReady=valid(factory);
  }
  mbedtls_platform_zeroize(&original,sizeof(original));
  if(esp_wifi_set_storage(WIFI_STORAGE_RAM)!=ESP_OK||nvs_open("eeg_net",NVS_READWRITE,&handle)!=ESP_OK)return;
  size_t bytes=sizeof(saved);
  esp_err_t rc=nvs_get_blob(handle,"saved",&saved,&bytes);
  if(rc==ESP_OK && bytes==sizeof(saved) && valid(saved))custom=true;
  else if(rc==ESP_ERR_NVS_NOT_FOUND)saved=factory;
  else return;
  active=saved;available=true;intent=custom?'P':'D';schedule();
}
static void tick(){
  receive();
  if(available){
    if(testing && !joining && online() && WiFi.SSID()==pending.ssid){
      if(pendingAction=='P'&&(nvs_set_blob(handle,"saved",&pending,sizeof(pending))!=ESP_OK||nvs_commit(handle)!=ESP_OK)){
        schedule();finish("STORAGE");
      }else{
        active=pending;intent=pendingAction;
        if(intent=='P'){saved=pending;custom=true;}
        finish("OK");
      }
    }
    if(testing && due(deadline)){schedule();finish("FAILED");}
    if(!online() && due(retry)){
      if(joining)connect(testing?pending:active);
      else {esp_wifi_connect();retry=millis()+5500;}
    }
  }
  if(!report||due(report))say();
}
}
