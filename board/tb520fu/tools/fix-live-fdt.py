#!/usr/bin/env python3
"""TB520FU: make the stock live FDT acceptable to UniXNU's ADT generator (see docs/ADT_STATUS.md).

Usage: fix-live-fdt.py IN.dtb OUT.dtb   (needs `dtc`, runs read-only on IN)
Fixups, each reported on stdout:
  1. /memory: one contiguous range (largest run of the reg list, adjacent banks merged)
  2. /cpus: timebase-frequency = 19200000 if missing
  3. /cpus/cpu-map removed (Linux-only topology node)
  4. /psci added (arm,psci-1.0, smc) if missing
"""
import re, subprocess, sys

def find_block(text, header_re, start=0):
    m = re.compile(header_re).search(text, start)
    if not m:
        return None
    i = text.index('{', m.start()); depth = 0
    for j in range(i, len(text)):
        if text[j] == '{': depth += 1
        elif text[j] == '}':
            depth -= 1
            if depth == 0:
                k = j + 1
                if text[k:k+1] == ';': k += 1
                return m.start(), k
    raise SystemExit('unbalanced braces')

def cells(s):
    return [int(x, 0) for x in re.findall(r'0x[0-9a-fA-F]+|\d+', s)]

def fix_text(text, log):
    # 1. memory
    blk = find_block(text, r'\n\s*memory(@[0-9a-fA-F]+)?\s*\{')
    if not blk:
        raise SystemExit('no /memory node')
    a, b = blk
    body = text[a:b]
    m = re.search(r'reg\s*=\s*<([^>]*)>;', body)
    v = cells(m.group(1))
    if len(v) % 4: raise SystemExit('memory reg is not 2+2 cells')
    banks = sorted((v[i] << 32 | v[i+1], v[i+2] << 32 | v[i+3]) for i in range(0, len(v), 4))
    runs = []
    for base, size in banks:
        if runs and runs[-1][0] + runs[-1][1] == base:
            runs[-1][1] += size
        else:
            runs.append([base, size])
    big = max(runs, key=lambda r: r[1])
    log.append(f'memory: {len(banks)} banks -> {len(runs)} runs; largest 0x{big[0]:x} + 0x{big[1]:x} ({big[1]/2**30:.2f} GiB)')
    new = f'reg = <0x{big[0]>>32:x} 0x{big[0]&0xffffffff:x} 0x{big[1]>>32:x} 0x{big[1]&0xffffffff:x}>;'
    body = body[:m.start()] + new + body[m.end():]
    text = text[:a] + body + text[b:]
    # 2/3. cpus
    blk = find_block(text, r'\n\s*cpus\s*\{')
    if not blk: raise SystemExit('no /cpus node')
    a, b = blk; cp = text[a:b]
    if 'timebase-frequency' not in cp:
        i = cp.index('{') + 1
        cp = cp[:i] + '\n\t\ttimebase-frequency = <0x124f800>;' + cp[i:]
        log.append('cpus: added timebase-frequency 19200000')
    else:
        log.append('cpus: timebase-frequency already present')
    cm = find_block(cp, r'\n\s*cpu-map\s*\{')
    if cm:
        cp = cp[:cm[0]] + cp[cm[1]:]
        log.append('cpus: removed cpu-map')
    text = text[:a] + cp + text[b:]
    # 4. psci: the generator needs it as a direct child of the root node
    if re.search(r'\n\tpsci\s*\{', text):
        log.append('root: /psci already a root child')
    else:
        nb = find_block(text, r'\n\t+psci\s*\{')
        if nb:
            block = text[nb[0]:nb[1]]
            text = text[:nb[0]] + text[nb[1]:]
            block = re.sub(r'\n\t+', lambda m: '\n\t' + '\t' * 0, block, count=1)
            i = text.rindex('};')
            text = text[:i] + block.lstrip('\n') + '\n' + text[i:]
            log.append('root: moved nested psci node to the root (phandles kept)')
        else:
            i = text.rindex('};')
            text = text[:i] + '\tpsci {\n\t\tcompatible = "arm,psci-1.0";\n\t\tmethod = "smc";\n\t};\n' + text[i:]
            log.append('root: added /psci arm,psci-1.0 smc')
    return text

def main():
    src, dst = sys.argv[1:3]
    dts = subprocess.run(['dtc', '-I', 'dtb', '-O', 'dts', src], capture_output=True, text=True, check=False)
    if not dts.stdout: raise SystemExit('dtc failed: ' + dts.stderr[-400:])
    log = []
    out = fix_text(dts.stdout, log)
    subprocess.run(['dtc', '-I', 'dts', '-O', 'dtb', '-o', dst], input=out, text=True, check=True, stderr=subprocess.DEVNULL)
    print('\n'.join(log)); print('wrote', dst)

if __name__ == '__main__':
    main()
