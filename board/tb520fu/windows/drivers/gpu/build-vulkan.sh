#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Builds the Adreno Vulkan driver (Mesa Turnip, ARM64X) for Windows. Meant for GitHub Actions (writes to /tmp).
# Needs on PATH: llvm-mingw 20261117, meson>=1.5, ninja, glslang, bison, flex, python mako/yaml/packaging.
# Origin: https://github.com/SharkyWoA/SharkyWoA-sheng (.github/workflows/adreno740-ci.yml)
# Origin-Commit: 888f5d78babff752b6a38f1cb5de60b34328004a
# Usage: build-vulkan.sh OUTDIR
set -euo pipefail
HERE=$(dirname "$(readlink -f "$0")")
OUT=$(mkdir -p "$1" && cd "$1" && pwd)
MESA27_COMMIT=3b45ed48e81f5237e66199add1d4aaa25150e270
fetch() { # url commit dir
  rm -rf "$3"; git init -q "$3"; git -C "$3" fetch -q --depth 1 "$1" "$2"; git -C "$3" checkout -q FETCH_HEAD; }
UMD=/tmp/a740-umd WOA=/tmp/tb710-woa
fetch https://github.com/SharkyWoA/Adreno740-UMD-Mesa 5a9b8c1ce457 "$UMD" 2>/dev/null || {
  rm -rf "$UMD"; git clone -q https://github.com/SharkyWoA/Adreno740-UMD-Mesa "$UMD"; git -C "$UMD" checkout -q 5a9b8c1ce457; }
fetch https://github.com/deinthoedoka/TB710FU-WOA 8fa14c359f61d23d89373e99fcbf7c0a1309e008 "$WOA"
git clone --depth 1 https://github.com/microsoft/DirectX-Headers.git /tmp/DirectX-Headers
curl -fsSL https://www.nuget.org/api/v2/package/Microsoft.Windows.WDK.ARM64/10.0.26100.2454 -o /tmp/wdk.zip
unzip -q -o /tmp/wdk.zip 'c/Include/*' -d /tmp/wdk
curl -fsSL https://www.nuget.org/api/v2/package/Microsoft.Windows.SDK.CPP/10.0.26100.2454 -o /tmp/sdk.zip
unzip -q -o /tmp/sdk.zip 'c/Include/*' -d /tmp/wdk
mkdir -p /tmp/wdk_shims/netinet /tmp/wdk_shims/arpa /tmp/wdk_shims/sys
printf '#pragma once\n' > /tmp/wdk_shims/dxmini.h
printf '#pragma once\n#define Z_FINISH 4\ntypedef void *gzFile;\nstatic inline gzFile gzopen(const char *p, const char *m) { (void)p;(void)m; return (gzFile)0; }\nstatic inline int gzwrite(gzFile f, const void *b, unsigned l) { (void)f;(void)b;(void)l; return 0; }\nstatic inline int gzflush(gzFile f, int fl) { (void)f;(void)fl; return 0; }\nstatic inline const char *gzerror(gzFile f, int *e) { (void)f; if (e) *e = 0; return ""; }\nstatic inline int gzclose(gzFile f) { (void)f; return 0; }\n' > /tmp/wdk_shims/zlib.h
printf '#pragma once\n#include <winsock2.h>\n#include <ws2tcpip.h>\n' > /tmp/wdk_shims/netinet/in.h
printf '#pragma once\n#include <winsock2.h>\n#include <ws2tcpip.h>\n' > /tmp/wdk_shims/arpa/inet.h
printf '#pragma once\n#include <winsock2.h>\n#include <ws2tcpip.h>\n' > /tmp/wdk_shims/sys/socket.h

rm -rf /tmp/mesa27 && mkdir -p /tmp/mesa27
git init /tmp/mesa27
git -C /tmp/mesa27 remote add origin https://gitlab.freedesktop.org/mesa/mesa.git
git -C /tmp/mesa27 fetch --depth 1 origin "$MESA27_COMMIT"
git -C /tmp/mesa27 checkout FETCH_HEAD
cp -a "$UMD/overlay/src/freedreno/drm/wddm" /tmp/mesa27/src/freedreno/drm/
python3 "$UMD/apply_turnip_27.py" /tmp/mesa27
patch -d /tmp/mesa27 -p1 < "$WOA/drivers/mesa-wddm/fd_wddm_gpu_util.patch"
python3 - << 'PATCH_M27_ARM64X'
import glob
from pathlib import Path
wdk_inc = sorted(glob.glob("/tmp/wdk/c/Include/*"))[0]
p = Path("/tmp/mesa27/meson.build")
t = p.read_text()
extra = (
    "  pre_args += [\n"
    "    '-I/tmp/DirectX-Headers/include',\n"
    f"    '-idirafter{wdk_inc}/shared',\n"
    f"    '-idirafter{wdk_inc}/um',\n"
    f"    '-idirafter{wdk_inc}/km',\n"
    "    '-idirafter/tmp/wdk_shims',\n"
    "    '-Wno-error=int-conversion',\n"
    "    '-Wno-error=incompatible-pointer-types',\n"
    "  ]\n"
)
anchor = "    '-DFD_WDDM',\n  ]\nendif\n"
assert anchor in t, "mesa27 meson.build FD_WDDM anchor missing"
p.write_text(t.replace(anchor, "    '-DFD_WDDM',\n  ]\n" + extra + "endif\n", 1))
PATCH_M27_ARM64X

cat > /tmp/arm64x-clang << 'EOF'
#!/bin/sh
for a in "$@"; do
  case "$a" in
    -E|-M|-MM|-dM|--version|-v|-print-*) exec aarch64-w64-mingw32-clang "$@" ;;
  esac
done
exec aarch64-w64-mingw32-clang -marm64x "$@"
EOF
cat > /tmp/arm64x-clang++ << 'EOF'
#!/bin/sh
is_compile=0
is_ep=0
out_obj=""
prev=""
for a in "$@"; do
  case "$a" in
    -E|-M|-MM|-dM|--version|-v|-print-*) exec aarch64-w64-mingw32-clang++ "$@" ;;
    -c) is_compile=1 ;;
    *entrypoints*.cc|*entrypoints*.cpp) is_ep=1 ;;
  esac
  if [ "$prev" = "-o" ]; then out_obj="$a"; fi
  prev="$a"
done
if [ "$is_compile" = "1" ] && [ "$is_ep" = "1" ] && [ -n "$out_obj" ]; then
  tmp_ec_obj="/tmp/arm64ec_ep_$$.obj"
  alt_hdr="/tmp/arm64ec_ep_alt_$$.h"
  arm64ec-w64-mingw32-clang++ "$@" -o "$tmp_ec_obj" || exit $?
  python3 - "$tmp_ec_obj" "$alt_hdr" << 'PYEOF'
import re, subprocess, sys
obj, hdr = sys.argv[1], sys.argv[2]
out = subprocess.check_output(["llvm-nm", "-u", "--format=just-symbols", obj], text=True, errors="ignore")
syms = sorted({s.strip().lstrip("#") for s in out.splitlines() if re.match(r"^#?_Z\d+tu_", s.strip())})
assert len(syms) > 100, f"Expected >100 tu_ C++ entrypoint symbols in {obj}, got {len(syms)}"
with open(hdr, "w", encoding="utf-8") as f:
    f.write("#if defined(_M_ARM64EC) || defined(__arm64ec__)\n")
    for i in range(0, len(syms), 32):
        chunk = " ".join(f"/alternatename:{s}=vk_entrypoint_stub /alternatename:#{s}=#vk_entrypoint_stub" for s in syms[i:i+32])
        f.write(f'__asm__(".section .drectve,\\"yn\\"\\n.ascii \\" {chunk} \\"\\n");\n')
    f.write("#endif\n")
print(f"[arm64ec-ep] generated {len(syms)} /alternatename entries for {obj}", file=sys.stderr)
PYEOF
  aarch64-w64-mingw32-clang++ -marm64x -include "$alt_hdr" "$@"
  rc=$?
  rm -f "$tmp_ec_obj" "$alt_hdr"
  exit $rc
fi
exec aarch64-w64-mingw32-clang++ -marm64x "$@"
EOF
chmod +x /tmp/arm64x-clang /tmp/arm64x-clang++
cat > /tmp/arm64x-mingw.ini << 'EOF'
[binaries]
c = '/tmp/arm64x-clang'
cpp = '/tmp/arm64x-clang++'
ar = 'llvm-ar'
strip = 'llvm-strip'
windres = 'aarch64-w64-mingw32-windres'
pkg-config = 'pkg-config'
[built-in options]
c_link_args = ['-Wl,--allow-multiple-definition']
cpp_link_args = ['-Wl,--allow-multiple-definition']
[host_machine]
system = 'windows'
cpu_family = 'aarch64'
cpu = 'aarch64'
endian = 'little'
EOF

cd /tmp/mesa27
# 1) Turnip Vulkan 1.4 ICD (ARM64X)
meson setup build-turnip27-arm64x --cross-file /tmp/arm64x-mingw.ini \
  -Dbuildtype=release -Dplatforms=windows \
  -Dgallium-drivers= \
  -Dvulkan-drivers=freedreno -Dfreedreno-kmds=msm \
  -Dopengl=false -Dgles1=disabled -Dgles2=disabled -Degl=disabled \
  -Dglx=disabled -Dllvm=disabled -Dspirv-tools=disabled \
  -Dmicrosoft-clc=disabled -Dvideo-codecs= -Dzstd=disabled \
  -Dzlib=disabled -Dexpat=disabled -Dxmlconfig=disabled \
  -Dbuild-tests=false -Dshader-cache=enabled
ninja -C build-turnip27-arm64x -j"$(nproc)" \
  src/freedreno/vulkan/vulkan_freedreno.dll \
  src/freedreno/vulkan/freedreno_icd.aarch64.json

cp build-turnip27-arm64x/src/freedreno/vulkan/vulkan_freedreno.dll "$OUT/"
cp "$WOA/drivers/tb710gpu/freedreno_icd.aarch64.json" "$OUT/"
cp "$HERE/INSTALL-VULKAN.cmd" "$HERE/install-vulkan.ps1" "$OUT/"
# the file must be ARM64X (also loads in x64 games) and export the Vulkan loader entry points
llvm-readobj --coff-load-config "$OUT/vulkan_freedreno.dll" | grep -q -e CHPEMetadataPointer -e DynamicValueRelocTable
llvm-readobj --coff-exports "$OUT/vulkan_freedreno.dll" | grep -E 'Name: vk'
llvm-readobj --coff-exports "$OUT/vulkan_freedreno.dll" | grep -q 'Name: vk_icdGetInstanceProcAddr'
llvm-readobj --coff-imports "$OUT/vulkan_freedreno.dll" | grep -E '^ +Name:'
sha256sum "$OUT"/*
ls -l "$OUT"
