#!/usr/bin/env python3
# uefipil-adsp-by-name.py <uefipil.cfg> [partition]
# The stock table finds the ADSP firmware partition by its type GUID (basic data). The Windows partition has that type too
# and comes first (sda), so the search fails (seen with SPSS in Android). Name the partition of the active slot instead.
import re, sys
path, label = sys.argv[1], (sys.argv[2] if len(sys.argv) > 2 else 'modem_b').encode()
wanted = (b'[FULL_ADSP]', b'[FULL_ADSP_DTB]')
out, section, named = [], None, {}
for line in open(path, 'rb').read().splitlines(keepends=True):
    body = line.rstrip(b'\r\n'); eol = line[len(body):]
    head = re.match(rb'\s*(\[[^\]]+\])', body)
    if head:
        section = head.group(1)
    if section in wanted:
        if re.match(rb'\s*#?\s*PartiLabel\s*=', body):
            if named.get(section):
                line = body if body.lstrip().startswith(b'#') else b'#' + body
                line += eol
            else:
                sep = re.search(rb'PartiLabel(\s*=\s*)', body).group(1)
                line = b'PartiLabel' + sep + label + eol
                named[section] = True
        elif re.match(rb'\s*PartiGuid\s*=', body):
            line = b'#' + body + eol
    out.append(line)
# The stock [FULL_ADSP_DTB] has no PartiLabel line at all: add one under the section header.
for name in wanted:
    if not named.get(name):
        for i, line in enumerate(out):
            if line.strip() == name:
                eol = line[len(line.rstrip(b'\r\n')):] or b'\n'
                out.insert(i + 1, b'PartiLabel = ' + label + eol)
                named[name] = True
                break
missing = [s.decode() for s in wanted if not named.get(s)]
if missing:
    sys.exit('uefipil.cfg changed: section not found: ' + ', '.join(missing))
open(path, 'wb').write(b''.join(out))
print('uefipil.cfg: ADSP firmware from partition ' + label.decode())
