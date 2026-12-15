"""Build the USB-configurable target from extracted Arduino ESP32 3.3.7 Windows SDKs."""
from pathlib import Path
import sys, os, subprocess, concurrent.futures as cf
from shutil import copyfile
import re

root=Path(__file__).resolve().parent
device=sys.argv[1] if len(sys.argv)>1 else 'eeg-002'
assert re.fullmatch(r'eeg-[0-9]{3}',device)
sdk=Path('esp32c3-libs')
base=Path('esp32-core-3.3.7')
tool='riscv32-esp-elf/bin/riscv32-esp-elf-'
core=base/'cores/esp32'
assert (sdk/'flags').is_dir() and core.is_dir()
libs=[base/'libraries'/name/'src' for name in ('WiFi','Network','WebServer','FS','Hash')]
sources=[f for f in core.glob('*') if f.suffix in ('.c','.cpp','.S')]+[f for lib in libs for f in lib.rglob('*') if f.suffix in ('.c','.cpp','.S')]
args=['-Os','-c','-DF_CPU=160000000L','-DARDUINO=10819','-DARDUINO_ESP32C3_DEV','-DARDUINO_ARCH_ESP32','-DARDUINO_BOARD="ESP32C3_DEV"','-DARDUINO_VARIANT="esp32c3"','-DARDUINO_PARTITION_default','-DARDUINO_USB_MODE=1','-DARDUINO_USB_CDC_ON_BOOT=1','-DCORE_DEBUG_LEVEL=0','-DESP32','@esp32c3-libs/flags/defines','-iprefix','esp32c3-libs/include/','@esp32c3-libs/flags/includes','-Iesp32c3-libs/dio_qspi/include']
args += ['-I'+str(p) for p in [core,base/'variants/esp32c3',*libs,Path('.')]]
out=Path('obj');out.mkdir(exist_ok=True)
def cc(f):
    o=str(out/('_'.join(f.parts)+'.o'))
    if f.name=='unit.cpp' or not os.path.exists(o) or f.stat().st_mtime>os.stat(o).st_mtime:
        ext=f.suffix[1:]
        cmd=[tool+('g++.exe' if ext=='cpp' else 'gcc.exe'),f'@esp32c3-libs/flags/{ext}_flags',*args,str(f),'-o',o]
        subprocess.run(cmd,check=True)
    return o
with cf.ThreadPoolExecutor(max_workers=8) as pool:objs=list(pool.map(cc,sources))
subprocess.run([tool+'ar.exe','rcs','core.a',*objs],check=True)
if '--core' in sys.argv:sys.exit(0)
copyfile(root/'include/provision.h','provision.h')
Path('unit.cpp').write_text('#define EEG_USB_CONFIG 1\n#define EEG_DEVICE_ID "'+device+'"\n'+(root/'src/main.cpp').read_text(encoding='utf8'),encoding='utf8')
subprocess.run([tool+'g++.exe','-Lesp32c3-libs/lib','-Lesp32c3-libs/ld','-Lesp32c3-libs/dio_qspi','-Wl,--wrap=esp_panic_handler','@esp32c3-libs/flags/ld_flags','@esp32c3-libs/flags/ld_scripts','-Wl,--start-group',cc(Path('unit.cpp')),'core.a','@esp32c3-libs/flags/ld_libs','-Wl,--end-group','-Wl,-EL','-o','unit.elf'],check=True)
subprocess.run([sys.executable,'-m','esptool','--chip','esp32c3','elf2image','--flash-mode','dio','--flash-freq','40m','--flash-size','4MB','-o','unit.bin','unit.elf'],check=True)
print('App bytes',Path('unit.bin').stat().st_size)
assert Path('unit.bin').stat().st_size<0x140000
