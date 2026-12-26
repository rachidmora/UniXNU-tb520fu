#!/bin/bash
# Signs tb520pogo.sys with a self-made test certificate (accepted by Windows only in test-signing mode).
# The private key stays in $KEYDIR on this machine. Never commit or share it.
set -euo pipefail
OUT=${OUT:-$HOME/tb/win/drv/out}; KEYDIR=${KEYDIR:-$HOME/tb/win/testkey}
command -v osslsigncode >/dev/null || { echo "missing osslsigncode: apt install osslsigncode" >&2; exit 1; }
umask 077; mkdir -p "$KEYDIR"
[ -f "$KEYDIR/key.pem" ] || openssl req -x509 -newkey rsa:2048 -sha256 -nodes -days 3650 -subj "/CN=TB520FU Test" \
  -addext "extendedKeyUsage=codeSigning" -addext "keyUsage=critical,digitalSignature" -keyout "$KEYDIR/key.pem" -out "$KEYDIR/cert.pem" 2>/dev/null
rm -f "$OUT/signed.sys"
osslsigncode sign -h sha256 -certs "$KEYDIR/cert.pem" -key "$KEYDIR/key.pem" -in "$OUT/tb520pogo.sys" -out "$OUT/signed.sys"
mkdir -p "$OUT/tb520pogo"; install -m 644 "$OUT/signed.sys" "$OUT/tb520pogo/tb520pogo.sys"; install -m 644 "$OUT/tb520pogo.inf" "$OUT/tb520pogo/"
rm -f "$OUT/signed.sys"; ls -l "$OUT/tb520pogo"; sha256sum "$OUT/tb520pogo/tb520pogo.sys"
