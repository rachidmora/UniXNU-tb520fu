#!/usr/bin/env python3
"""Puts Windows 11 on the TB520FU's own Windows partitions, from Linux on the tablet. No Windows Setup is needed.

  sudo python3 install-windows.py win11.esd DRIVERS             checks everything, changes nothing
  sudo python3 install-windows.py win11.esd DRIVERS --apply     asks, then formats win_esp and windows and installs

DRIVERS is the folder that drivers/tb520pogo/sign.sh made (signed keyboard and touch drivers, testcert.reg).
Writes only to partitions 18 (win_esp) and 19 (windows) of /dev/sda, checked by name, position and type.
Method after deinthoedoka/TB710FU-WOA (MIT), packaging/woa-pack/build_direct_stage_a.py, which boots Windows on the same SoC:
wimlib applies the image to a 4096-byte-sector NTFS volume, an answer file skips the setup questions.
Windows needs the UEFI build with the storage device in its DSDT; with other builds it cannot start from here.
"""
import os, re, shutil, struct, subprocess, sys, tempfile, time, uuid, zlib
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import bcd

DISK, SEC = '/dev/sda', 4096
ESP = (18, 'win_esp', 12526080, 12657151, 'C12A7328-F81F-11D2-BA4B-00A0C93EC93B')
WIN = (19, 'windows', 12657152, 33621759, 'EBD0A0A2-B9E5-4433-87C0-68B6B72699C7')
EDITION = 'Windows 11 Pro'
TOOLS = {'mkfs.ntfs': 'ntfs-3g', 'ntfscat': 'ntfs-3g', 'ntfscp': 'ntfs-3g', 'ntfsls': 'ntfs-3g', 'wimlib-imagex': 'wimtools', 'mkfs.fat': 'dosfstools', 'mmd': 'mtools', 'mcopy': 'mtools'}
FONTS = ('segmono_boot.ttf', 'segoe_slboot.ttf', 'wgl4_boot.ttf')
USER = 'User'

COMPONENT = ('processorArchitecture="arm64" publicKeyToken="31bf3856ad364e35" language="neutral" versionScope="nonSxS" '
             'xmlns:wcm="http://schemas.microsoft.com/WMIConfig/2002/State" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance"')
SPECIALIZE = [
    r'reg add HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\OOBE /v BypassNRO /t REG_DWORD /d 1 /f',
    r'reg add HKLM\SYSTEM\CurrentControlSet\Control\BitLocker /v PreventDeviceEncryption /t REG_DWORD /d 1 /f',
    r'cmd /c mkdir C:\Windows\Setup\Scripts &amp; copy /Y C:\TB520\SetupComplete.cmd C:\Windows\Setup\Scripts\SetupComplete.cmd',
    r'cmd /c C:\TB520\drivers.cmd',
]
UNATTEND = f'''<?xml version="1.0" encoding="utf-8"?>
<unattend xmlns="urn:schemas-microsoft-com:unattend">
  <settings pass="specialize">
    <component name="Microsoft-Windows-Shell-Setup" {COMPONENT}>
      <ComputerName>TB520FU</ComputerName>
      <TimeZone>Morocco Standard Time</TimeZone>
    </component>
    <component name="Microsoft-Windows-Deployment" {COMPONENT}>
      <RunSynchronous>
''' + ''.join(f'''        <RunSynchronousCommand wcm:action="add"><Order>{i}</Order><Path>{c}</Path></RunSynchronousCommand>
''' for i, c in enumerate(SPECIALIZE, 1)) + f'''      </RunSynchronous>
    </component>
  </settings>
  <settings pass="oobeSystem">
    <component name="Microsoft-Windows-International-Core" {COMPONENT}>
      <InputLocale>040c:0000040c</InputLocale>
      <SystemLocale>en-US</SystemLocale>
      <UILanguage>en-US</UILanguage>
      <UserLocale>en-US</UserLocale>
    </component>
    <component name="Microsoft-Windows-Shell-Setup" {COMPONENT}>
      <OOBE>
        <HideEULAPage>true</HideEULAPage>
        <HideLocalAccountScreen>true</HideLocalAccountScreen>
        <HideOEMRegistrationScreen>true</HideOEMRegistrationScreen>
        <HideOnlineAccountScreens>true</HideOnlineAccountScreens>
        <HideWirelessSetupInOOBE>true</HideWirelessSetupInOOBE>
        <ProtectYourPC>3</ProtectYourPC>
      </OOBE>
      <UserAccounts>
        <LocalAccounts>
          <LocalAccount wcm:action="add">
            <Password><Value></Value><PlainText>true</PlainText></Password>
            <Group>Administrators</Group>
            <DisplayName>{USER}</DisplayName>
            <Name>{USER}</Name>
          </LocalAccount>
        </LocalAccounts>
      </UserAccounts>
      <AutoLogon>
        <Enabled>true</Enabled>
        <LogonCount>999</LogonCount>
        <Username>{USER}</Username>
        <Password><Value></Value><PlainText>true</PlainText></Password>
      </AutoLogon>
    </component>
  </settings>
</unattend>
'''
LOCAL_SIGN = r'''# Second way, used when Windows does not accept the catalog made on Linux. Method of deinthoedoka/TB710FU-WOA (MIT), install_wifi.ps1:
# a certificate made by this Windows itself signs the driver and a new catalog. The private key is deleted afterwards.
param([string]$Name)
$ErrorActionPreference = 'Stop'
$dir = "C:\TB520\local\$Name"
New-Item -ItemType Directory -Force $dir | Out-Null
Copy-Item -Force "C:\TB520\drv\$Name.sys", "C:\TB520\drv\$Name.inf" $dir
$cert = New-SelfSignedCertificate -Type CodeSigningCert -Subject "CN=TB520FU Local $Name" -CertStoreLocation Cert:\LocalMachine\My -NotBefore ([datetime]'2024-01-01') -NotAfter ([datetime]'2036-12-31')
$cer = "C:\TB520\local\$Name.cer"
Export-Certificate -Cert $cert -FilePath $cer -Force | Out-Null
# certutil, not Import-Certificate: TB710FU-WOA found that Import-Certificate is refused (0x80070005) while Windows Setup runs.
foreach ($store in 'Root', 'TrustedPublisher') { certutil.exe -f -addstore $store $cer | Out-Null; if ($LASTEXITCODE) { "certutil $store failed: $LASTEXITCODE" } }
"local sys: " + (Set-AuthenticodeSignature -FilePath "$dir\$Name.sys" -Certificate $cert -HashAlgorithm SHA256).Status
New-FileCatalog -Path $dir -CatalogFilePath "$dir\$Name.cat" -CatalogVersion 2 | Out-Null
$status = (Set-AuthenticodeSignature -FilePath "$dir\$Name.cat" -Certificate $cert -HashAlgorithm SHA256).Status
"local cat: $status"
Remove-Item -Force ("Cert:\LocalMachine\My\" + $cert.Thumbprint) -DeleteKey
if ($status -ne 'Valid') { exit 1 }
pnputil /add-driver "$dir\$Name.inf" /install
exit 0
'''
DRIVERS_CMD = r'''@echo off
set LOG=C:\TB520\drivers.log
echo === %DATE% %TIME% >> %LOG%
rem There is no clock driver: Windows starts in April 2024, before the certificate was made, and then does not accept it.
powershell -NoProfile -ExecutionPolicy Bypass -Command "$t=[datetime]::SpecifyKind([datetime]'INSTALLED','Utc'); if ([datetime]::UtcNow -lt $t) { Set-Date $t.ToLocalTime() }" >> %LOG% 2>&1
certutil -f -addstore Root C:\TB520\drv\tb520.cer >> %LOG% 2>&1
certutil -f -addstore TrustedPublisher C:\TB520\drv\tb520.cer >> %LOG% 2>&1
rem pnputil asks with a window when the publisher is not trusted, and nobody can answer it here: install only what verifies.
for %%n in (tb520pogo tb520touch) do call :one %%n
exit /b 0
:one
powershell -NoProfile -ExecutionPolicy Bypass -Command "$s=Get-AuthenticodeSignature C:\TB520\drv\%1.cat; '%1: ' + $s.Status + ' ' + $s.StatusMessage; if ($s.Status -ne 'Valid') { exit 1 }" >> %LOG% 2>&1
if errorlevel 1 goto local
pnputil /add-driver C:\TB520\drv\%1.inf /install >> %LOG% 2>&1
exit /b 0
:local
powershell -NoProfile -ExecutionPolicy Bypass -File C:\TB520\local-sign.ps1 %1 >> %LOG% 2>&1
exit /b 0
'''
SETUPCOMPLETE = r'''@echo off
call C:\TB520\drivers.cmd
powercfg /h off
pnputil /enum-devices /problem > C:\TB520\problem-devices.txt 2>&1
rem Without any input device nobody can shut Windows down: do it after 15 minutes. "shutdown /a" stops it.
findstr /c:"TBKB0520" C:\TB520\problem-devices.txt >nul && findstr /c:"TBTP0520" C:\TB520\problem-devices.txt >nul && shutdown /s /t 900
exit /b 0
'''


def stop(text): sys.exit('STOP, nothing changed: ' + text)


def run(*cmd, **kw):
    print('+', ' '.join(map(str, cmd)), flush=True)
    return subprocess.run([str(c) for c in cmd], check=True, **kw)


def layout():
    fd = os.open(DISK, os.O_RDONLY)
    try:
        h = os.pread(fd, SEC, SEC); n, esz, crc = struct.unpack_from('<III', h, 80)
        arr = os.pread(fd, n * esz, struct.unpack_from('<Q', h, 72)[0] * SEC)
    finally: os.close(fd)
    if h[:8] != b'EFI PART' or esz != 128 or zlib.crc32(arr) != crc: stop('the partition table is not readable')
    ids = []
    for num, name, first, last, kind in (ESP, WIN):
        e = arr[(num - 1) * 128:num * 128]
        got = (e[56:128].decode('utf-16-le').split('\0')[0], *struct.unpack_from('<QQ', e, 32), str(uuid.UUID(bytes_le=e[:16])).upper())
        if got != (name, first, last, kind): stop(f'partition {num} is not the {name} partition: {got}')
        sysfs = Path(f'/sys/class/block/sda{num}')
        if not sysfs.exists(): stop('Linux does not see the new partitions yet: restart Linux first')
        if (int((sysfs / 'start').read_text()) * 512, int((sysfs / 'size').read_text()) * 512) != (first * SEC, (last - first + 1) * SEC):
            stop(f'Linux sees {name} at another place: restart Linux first')
        if any(os.scandir(sysfs / 'holders')): stop(f'{name} is in use')
        ids.append(uuid.UUID(bytes_le=e[16:32]))
    mounts = subprocess.run(['findmnt', '-rno', 'SOURCE'], capture_output=True, text=True).stdout.split()
    if {m.split('[')[0] for m in mounts} & {f'/dev/sda{ESP[0]}', f'/dev/sda{WIN[0]}'}: stop('a Windows partition is mounted')
    return uuid.UUID(bytes_le=h[56:72]), *ids


def edition(esd):
    text = subprocess.run(['wimlib-imagex', 'info', esd], capture_output=True, text=True, check=True).stdout
    for block in text.split('\n\n'):
        f = dict(re.findall(r'(?m)^([A-Za-z ]+?):\s+(.*?)\s*$', block))
        if f.get('Name') == EDITION and f.get('Architecture') == 'ARM64': return f['Index'], int(f['Total Bytes'])
    stop(f'{esd} has no {EDITION} for ARM64')


def patch_system(path):
    """Storage units other than the boot disk stay offline (SanPolicy 4). No crash dump: it would need a driver of its own."""
    import hivex
    h = hivex.Hivex(path, write=True)
    def key(*names):
        n = h.root()
        for name in names:
            n = h.node_get_child(n, name)
            if n is None: raise SystemExit('missing registry key ' + '/'.join(names))
        return n
    for names, value, number in ((('ControlSet001', 'Services', 'partmgr', 'Parameters'), 'SanPolicy', 4),
                                 (('ControlSet001', 'Control', 'CrashControl'), 'CrashDumpEnabled', 0),
                                 (('ControlSet001', 'Control', 'CrashControl'), 'AutoReboot', 0)):
        h.node_set_value(key(*names), {'key': value, 't': 4, 'value': struct.pack('<I', number)})
    h.commit(None)


def certificate(reg):
    """The certificate of drivers/tb520pogo/sign.sh (DER) out of its registry file: property 32 of the store entry."""
    text = Path(reg).read_bytes().decode('utf-16')
    blob = bytes.fromhex(re.search(r'"Blob"=hex:([0-9a-f,]+)', text)[1].replace(',', ''))
    at = 0
    while at < len(blob):
        kind, _, size = struct.unpack_from('<III', blob, at); at += 12
        if kind == 32 and blob[at:at + 1] == b'\x30': return blob[at:at + size]
        at += size
    stop(f'no certificate in {reg}')


def crlf(path, text, bom=False): Path(path).write_bytes((b'\xef\xbb\xbf' if bom else b'') + text.replace('\n', '\r\n').encode())


def main():
    args = [a for a in sys.argv[1:] if a != '--apply']
    if len(args) != 2: sys.exit(__doc__)
    if os.geteuid(): stop('run with sudo')
    esd, drv = args
    for t, package in TOOLS.items():
        if not shutil.which(t): stop(f'missing {t}: sudo apt install {package}')
    try: import hivex                                      # noqa: F401
    except ImportError: stop('missing python3-hivex: sudo apt install python3-hivex')
    need = ('tb520pogo.inf', 'tb520pogo.sys', 'tb520pogo.cat', 'tb520touch.inf', 'tb520touch.sys', 'tb520touch.cat', 'testcert.reg')
    missing = [n for n in need if not (Path(drv) / n).is_file()]
    if missing: stop(f'missing in {drv}: ' + ' '.join(missing))
    now = time.strftime('%Y-%m-%dT%H:%M:%S', time.gmtime())
    if now < '2026-12-26': stop('the clock of this Linux is wrong')
    cer = certificate(Path(drv) / 'testcert.reg')
    disk, esp_id, win_id = layout()
    index, size = edition(esd)
    print(f'{EDITION}, image {index}, {size / 2**30:.1f} GiB unpacked')
    for n in (ESP, WIN): print(f'  {DISK}{n[0]}  {n[1]:8} {(n[3] - n[2] + 1) * SEC / 2**30:6.1f} GiB  will be formatted')
    if '--apply' not in sys.argv: print('All checks passed. Nothing was changed.'); return
    if input('Type INSTALL WINDOWS to format these two partitions and install: ') != 'INSTALL WINDOWS': stop('not confirmed')
    esp, win = f'{DISK}{ESP[0]}', f'{DISK}{WIN[0]}'

    with tempfile.TemporaryDirectory(prefix='tb520win.') as t:
        t = Path(t)
        run('mkfs.ntfs', '-F', '-Q', '-s', SEC, '-c', 4096, '-H', 255, '-S', 63, '-p', WIN[2], '-L', 'Windows', win)
        print('copying Windows, this takes several minutes', flush=True)
        run('wimlib-imagex', 'apply', esd, index, win)
        hive = t / 'SYSTEM'
        with open(hive, 'wb') as f: run('ntfscat', win, '/Windows/System32/config/SYSTEM', stdout=f)
        patch_system(str(hive))
        run('ntfscp', win, hive, '/Windows/System32/config/SYSTEM')
        crlf(t / 'unattend.xml', UNATTEND, bom=True)
        for target in ('/Windows/System32/Sysprep/unattend.xml', '/Unattend.xml'): run('ntfscp', win, t / 'unattend.xml', target)
        # Our files as a second small image: wimlib keeps the volume consistent without mounting it.
        extra = t / 'extra/TB520'; (extra / 'drv').mkdir(parents=True)
        for n in need: shutil.copyfile(Path(drv) / n, extra / 'drv' / n)
        (extra / 'drv/tb520.cer').write_bytes(cer)
        crlf(extra / 'drivers.cmd', DRIVERS_CMD.replace('INSTALLED', now)); crlf(extra / 'SetupComplete.cmd', SETUPCOMPLETE); crlf(extra / 'local-sign.ps1', LOCAL_SIGN)
        run('wimlib-imagex', 'capture', t / 'extra', t / 'extra.wim', 'tb520', '--compress=none', stdout=subprocess.DEVNULL)
        run('wimlib-imagex', 'apply', t / 'extra.wim', 1, win)

        # Start partition
        run('wimlib-imagex', 'extract', esd, index, '/Windows/Boot/EFI/bootmgfw.efi', '/Windows/Boot/EFI/boot.stl',
            *[f'/Windows/Boot/Fonts/{f}' for f in FONTS], f'--dest-dir={t}', '--no-acls', '--no-attributes')
        (t / 'BCD').write_bytes(bcd.build(disk, esp_id, win_id))
        run('mkfs.fat', '-F', 32, '-S', SEC, '-s', 1, '-h', ESP[2], '-n', 'WINESP', esp)
        env = dict(os.environ, MTOOLS_SKIP_CHECK='1')
        run('mmd', '-i', esp, '::/EFI', '::/EFI/Boot', '::/EFI/Microsoft', '::/EFI/Microsoft/Boot', '::/EFI/Microsoft/Boot/Fonts', env=env)
        for source, target in [('bootmgfw.efi', 'EFI/Boot/bootaa64.efi'), ('bootmgfw.efi', 'EFI/Microsoft/Boot/bootmgfw.efi'),
                               ('boot.stl', 'EFI/Microsoft/Boot/boot.stl'), ('BCD', 'EFI/Microsoft/Boot/BCD')] + \
                              [(f, 'EFI/Microsoft/Boot/Fonts/' + f) for f in FONTS]:
            run('mcopy', '-o', '-i', esp, t / source, '::/' + target, env=env)
            back = subprocess.run(['mtype', '-i', esp, '::/' + target], capture_output=True, env=env, check=True).stdout
            if back != (t / source).read_bytes(): sys.exit(f'FAILED: {target} reads back differently')
        os.sync()
        for name, original in (('/Windows/System32/config/SYSTEM', hive), ('/Unattend.xml', t / 'unattend.xml'), ('/TB520/drv/tb520pogo.sys', extra / 'drv/tb520pogo.sys')):
            if subprocess.run(['ntfscat', win, name], capture_output=True, check=True).stdout != original.read_bytes(): sys.exit(f'FAILED: {name} reads back differently')
        for name in ('/Windows/System32/winload.efi', '/Windows/System32/ntoskrnl.exe', '/Windows/System32/drivers/storufs.sys'):
            if len(subprocess.run(['ntfscat', win, name], capture_output=True, check=True).stdout) < 100000: sys.exit(f'FAILED: {name} is missing')
    if layout() != (disk, esp_id, win_id): sys.exit('FAILED: the partition table changed')
    print('OK: Windows is on the partition. Start it with uboot-windows.img (fastboot boot).')


if __name__ == '__main__': main()
