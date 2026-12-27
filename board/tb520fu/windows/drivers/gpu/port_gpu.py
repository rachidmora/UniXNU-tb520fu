# SPDX-License-Identifier: AGPL-3.0-or-later
"""Ports TB710FU-WOA's tb710gpu (AGPL-3.0) to the Lenovo TB520FU, first stage: the GPU core is kept, every access to the
TB710FU's panel hardware is taken out. The picture is copied into the framebuffer UEFI left (2944x1840), 60 Hz, no
mode set, no brightness. Also writes an INF without user-mode drivers (they are not built yet).
usage: port_gpu.py SOURCE_DIR OUT_DIR"""
import re, shutil, sys
from pathlib import Path

source, out = Path(sys.argv[1]), Path(sys.argv[2])
shutil.copytree(source, out)
disp = out / 'src' / 'disp.c'
text = disp.read_text(encoding='utf-8').replace('\r\n', '\n')

def sub(old, new):
    global text
    assert text.count(old) == 1, ('disp.c changed', old, text.count(old))
    text = text.replace(old, new)

def sub_re(pattern, new):
    global text
    text, n = re.subn(pattern, lambda m: new, text, flags=re.S | re.M)
    assert n == 1, ('disp.c changed', pattern, n)

def leave_early(name, statement):
    """Puts a return at the top of a function's definition (not of its prototype)."""
    global text
    pattern = r'^(static [A-Z]+ ' + name + r'\([^;{)]*\)\n\{\n)'
    text, n = re.subn(pattern, lambda m: m.group(1) + '    ' + statement + ' /* TB520FU: no panel access */\n', text, flags=re.M)
    assert n == 1, ('disp.c changed', name, n)

leave_early('DispSetupMdssSmmuBypass', 'return FALSE;')
leave_early('DispHwSetRefreshHz', 'return (Hz == 60u);')
leave_early('DispHwSetDbv', 'return TRUE;')
leave_early('DispHwPanelSleep', 'return;')
leave_early('DispHwPanelWake', 'return;')
leave_early('Sy7758InitHardware', 'return;')
leave_early('DispTryZeroCopyDirectScanout', 'return FALSE;')
leave_early('DispTryImmediateDirectFlip', 'return FALSE;')

# Display registers are never mapped: every later use in the source checks these pointers first.
for var in ('g_MdpVa   ', 'g_DispCcVa', 'g_Dsi0Va  ', 'g_Dsi1Va  '):
    sub_re(r'^        ' + var + r' = \(volatile UCHAR \*\)MmMapIoSpaceEx\([^\n]*;\n', f'        {var} = NULL;\n')

sub('#define TB710_FB_WIDTH        3200u', '#define TB710_FB_WIDTH        2944u')
sub('#define TB710_FB_HEIGHT       2000u', '#define TB710_FB_HEIGHT       1840u')
sub('C_ASSERT(TB710_DSI_DMA_SCHED_LINE == 2235u);\n', '')  # panel command timing, unused here
# Never guess a framebuffer: without the one from UEFI the driver must fail to start.
sub('''    if (g_PostInfo.Width == 0 || g_PostInfo.Height == 0) {''', '''    if (g_PostInfo.Width != TB710_FB_WIDTH || g_PostInfo.Height != TB710_FB_HEIGHT ||
        g_PostInfo.PhysicAddress.QuadPart == 0) {
        LogPrint("disp: unexpected UEFI framebuffer, not starting\\n");
        return STATUS_GRAPHICS_STALE_MODESET;
    }
    if (g_PostInfo.Width == 0 || g_PostInfo.Height == 0) {''')

sub_re(r'^static const TB710_REFRESH_MODE kTb710RefreshModes\[\] = \{\n.*?\n\};\n',
       'static const TB710_REFRESH_MODE kTb710RefreshModes[] = {\n    {  60u, 0u, 2100u, 0u, 0u },\n};\n')
sub('static volatile LONG            g_TargetHz = 120;', 'static volatile LONG            g_TargetHz = 60;')
sub('return (Tb710LookupRefreshMode((UINT)hz) != NULL) ? (UINT)hz : 120u;', 'return (Tb710LookupRefreshMode((UINT)hz) != NULL) ? (UINT)hz : 60u;')
sub('    g_TargetHz = 120;\n', '    g_TargetHz = 60;\n')
sub('    g_HwPanelHz = 120u;\n    Sy7758InitHardware();', '    g_HwPanelHz = 60u;\n    Sy7758InitHardware();')
disp.write_text(text, encoding='utf-8')

inf = (out / 'Adreno750.inf').read_text(encoding='utf-8').replace('\r\n', '\n')
drop = re.compile(r'(\.dll|\.json|UserModeDriver|InstalledDisplayDrivers|OpenGL|Khronos|Adreno750_Umd|\[SourceDisksFiles\]x)')
lines, skip = [], False
for line in inf.split('\n'):
    if line.startswith('['):
        skip = line.startswith('[Adreno750_Umd')
    if line.startswith('CopyFiles='):
        line = 'CopyFiles=Adreno750_Kmd'
    if skip or (drop.search(line) and not line.startswith('[')):
        continue
    lines.append(line.replace('TB710FU-WOA', 'TB520FU port').replace('A750.TB710FU.2026', 'A750.TB520FU'))
(out / 'Adreno750.inf').write_text('\r\n'.join(lines), encoding='utf-8')
