#!/bin/bash
# Signs tb520pogo.sys and its catalog with a self-made test certificate (accepted by Windows only in test-signing mode).
# The private key stays in $KEYDIR on this machine. Never commit or share it.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
OUT=${OUT:-$HOME/tb/win/drv/out}; KEYDIR=${KEYDIR:-$HOME/tb/win/testkey}
for t in osslsigncode git make gcc openssl python3; do command -v $t >/dev/null || { echo "missing $t: apt install osslsigncode git make gcc openssl python3" >&2; exit 1; }; done
umask 077; mkdir -p "$KEYDIR"
[ -f "$KEYDIR/key.pem" ] || openssl genrsa -out "$KEYDIR/key.pem" 2048 2>/dev/null
# "openssl req -x509" adds CA:TRUE. Windows (not Windows PE) refuses such a certificate as a signer: "basic constraint extension
# has not been observed". So: CA:FALSE, and valid from 2024 on, because Windows on this tablet has no clock and starts in 2024.
if [ ! -f "$KEYDIR/cert.pem" ] || openssl x509 -in "$KEYDIR/cert.pem" -noout -text | grep -q "CA:TRUE"; then
  CA=$(mktemp -d "$KEYDIR/ca.XXXXXX"); : > "$CA/db"; openssl rand -hex 16 | sed 's/^./4/' > "$CA/serial"
  cat > "$CA/cnf" <<EOF
[ca]
default_ca = c
[c]
database = $CA/db
serial = $CA/serial
new_certs_dir = $CA
default_md = sha256
policy = p
x509_extensions = v
[p]
commonName = supplied
[v]
basicConstraints = critical,CA:FALSE
keyUsage = critical,digitalSignature
extendedKeyUsage = codeSigning
subjectKeyIdentifier = hash
[req]
distinguished_name = d
[d]
EOF
  openssl req -new -config "$CA/cnf" -key "$KEYDIR/key.pem" -subj "/CN=TB520FU Test Signing" -out "$CA/req"
  openssl ca -batch -selfsign -notext -config "$CA/cnf" -keyfile "$KEYDIR/key.pem" -in "$CA/req" -startdate 20240101000000Z -enddate 20361231000000Z \
    -out "$KEYDIR/cert.pem" 2>"$CA/log" || { cat "$CA/log" >&2; exit 1; }
  echo "new test certificate:"; openssl x509 -in "$KEYDIR/cert.pem" -noout -subject -dates
fi
rm -f "$OUT/signed.sys"
osslsigncode sign -h sha256 -certs "$KEYDIR/cert.pem" -key "$KEYDIR/key.pem" -in "$OUT/tb520pogo.sys" -out "$OUT/signed.sys"
P="$OUT/tb520pogo"; mkdir -p "$P"; rm -f "$P"/*
install -m 644 "$OUT/signed.sys" "$P/tb520pogo.sys"; install -m 644 "$OUT/tb520pogo.inf" "$P/"; rm -f "$OUT/signed.sys"

# Windows needs a signed catalog for the package (drvload error 0xe000022f without it). GPL tool, fixed commit, only run here.
GC="$(dirname "$OUT")/generate-cat-file"
[ -d "$GC/.git" ] || git clone -q https://github.com/LINBIT/generate-cat-file "$GC"
git -C "$GC" checkout -qf 65ebf4de79a42b0a1104fbef37b1c207ff13e1e9
make -C "$GC" >/dev/null 2>&1
(cd "$P" && "$GC/gencat.sh" -T "$(date -u +%y%m%d%H%M%SZ)" -O _v100_ARM64_24H2 -A 2:10.0 -h TBKB0520 -o "$OUT/unsigned.cat" tb520pogo.inf tb520pogo.sys)
osslsigncode sign -h sha256 -certs "$KEYDIR/cert.pem" -key "$KEYDIR/key.pem" -in "$OUT/unsigned.cat" -out "$P/tb520pogo.cat"
chmod 644 "$P/tb520pogo.cat"; rm -f "$OUT/unsigned.cat"

# Second package, for the Windows PE test image only (see the comment in the file).
install -m 644 "$HERE/tb520vhfpe.inf" "$P/"
(cd "$P" && "$GC/gencat.sh" -T "$(date -u +%y%m%d%H%M%SZ)" -O _v100_ARM64_24H2 -A 2:10.0 -h HID_DEVICE_SYSTEM_VHF -o "$OUT/unsigned.cat" tb520vhfpe.inf)
osslsigncode sign -h sha256 -certs "$KEYDIR/cert.pem" -key "$KEYDIR/key.pem" -in "$OUT/unsigned.cat" -out "$P/tb520vhfpe.cat"
chmod 644 "$P/tb520vhfpe.cat"; rm -f "$OUT/unsigned.cat"

# Touchscreen driver, if ../tb520touch/build.sh has made it.
if [ -f "$OUT/tb520touch.sys" ]; then
  osslsigncode sign -h sha256 -certs "$KEYDIR/cert.pem" -key "$KEYDIR/key.pem" -in "$OUT/tb520touch.sys" -out "$P/tb520touch.sys"
  install -m 644 "$OUT/tb520touch.inf" "$P/"; chmod 644 "$P/tb520touch.sys"
  (cd "$P" && "$GC/gencat.sh" -T "$(date -u +%y%m%d%H%M%SZ)" -O _v100_ARM64_24H2 -A 2:10.0 -h TBTP0520 -o "$OUT/unsigned.cat" tb520touch.inf tb520touch.sys)
  osslsigncode sign -h sha256 -certs "$KEYDIR/cert.pem" -key "$KEYDIR/key.pem" -in "$OUT/unsigned.cat" -out "$P/tb520touch.cat"
  chmod 644 "$P/tb520touch.cat"; rm -f "$OUT/unsigned.cat"
fi

# The certificate (public part only) as a registry file, so that the Windows PE test image trusts it while it runs.
openssl x509 -in "$KEYDIR/cert.pem" -outform DER | python3 -Ic '
import hashlib, struct, sys
der = sys.stdin.buffer.read(); sha = hashlib.sha1(der).digest()
blob = struct.pack("<III", 3, 1, 20) + sha + struct.pack("<III", 32, 1, len(der)) + der
out = ["Windows Registry Editor Version 5.00", ""]
for store in ("ROOT", "TrustedPublisher"):
    out += ["[HKEY_LOCAL_MACHINE\\SOFTWARE\\Microsoft\\SystemCertificates\\%s\\Certificates\\%s]" % (store, sha.hex().upper()),
            "\"Blob\"=hex:" + ",".join("%02x" % b for b in blob), ""]
open(sys.argv[1], "wb").write(b"\xff\xfe" + "\r\n".join(out).encode("utf-16-le"))' "$P/testcert.reg"
chmod 644 "$P/testcert.reg"
ls -l "$P"; (cd "$P" && sha256sum *)
