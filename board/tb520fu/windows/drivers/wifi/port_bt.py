#!/usr/bin/env python3
# Changes TB710FU-WOA's tb710bt.c (MIT) for the TB520FU build: port_bt.py <file>
# Windows loads its Bluetooth stack only if the transport reports ScoSupportHCIBypass (2) and one SCO channel
# (Microsoft, IOCTL_BTHX_QUERY_CAPABILITIES). Theirs reports 0 and 0: here Windows stopped the device (Code 10).
import re, sys
p = sys.argv[1]
s = open(p, 'rb').read()
for name, value in ((b'ScoSupport', b'2u'), (b'MaxScoChannels', b'1u')):
    s, n = re.subn(rb'caps->' + name + rb' = 0u;[^\r\n]*', b'caps->' + name + b' = ' + value + b';', s)
    assert n == 1, ('tb710bt.c changed', name)
open(p, 'wb').write(s)
