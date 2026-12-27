#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Builds the Adreno D3D11 user-mode driver (DXVK, ARM64X). Meant for GitHub Actions, after build-vulkan.sh (uses its WDK in /tmp/wdk).
# Origin: https://github.com/SharkyWoA/SharkyWoA-sheng (.github/workflows/adreno740-ci.yml)
# Origin-Commit: 888f5d78babff752b6a38f1cb5de60b34328004a
# The D3D11 source is taken before its UBWC scanout work (2026-12-20), which needs a newer kernel driver than tb710gpu.
# D3D11 source commit: 1be4577a5a5b35f2d60618bc0e904a7d1d73e824
# Usage: build-d3d11.sh OUTDIR
set -euo pipefail
OUT=$(mkdir -p "$1" && cd "$1" && pwd)
fetch() { rm -rf "$3"; git init -q "$3"; git -C "$3" fetch -q --depth 1 "$1" "$2"; git -C "$3" checkout -q FETCH_HEAD; }
fetch https://github.com/SharkyWoA/Adreno740-D3D11-DXVK 1be4577a5a5b35f2d60618bc0e904a7d1d73e824 /tmp/a740/umd/d3d11
# the D3D11 driver includes ../../kmd/src/adreno740_escape.h: give it the header of the kernel driver we really use
fetch https://github.com/deinthoedoka/TB710FU-WOA 8fa14c359f61d23d89373e99fcbf7c0a1309e008 /tmp/tb710-woa
mkdir -p /tmp/a740/kmd/src && cp /tmp/tb710-woa/drivers/tb710gpu/src/*.h /tmp/a740/kmd/src/
fetch https://github.com/anonymix007/dxvk 086cea5b0008506d2c0779722f088998b0f00982 /tmp/dxvk-umd
git -C /tmp/dxvk-umd submodule update -q --init --recursive --depth 1 include/vulkan include/spirv subprojects/dxbc-spirv
python3 /tmp/a740/umd/d3d11/apply_dxvk_adreno740.py /tmp/dxvk-umd
WDK_INC=$(ls -d /tmp/wdk/c/Include/* | head -n 1)
make -C /tmp/a740/umd/d3d11 -j"$(nproc)" PREFIX=aarch64-w64-mingw32 EXTRA_FLAGS=-marm64x UMD_NAME=adreno740_d3d11umd \
  DXVK_PATH=/tmp/dxvk-umd WDK_INC="$WDK_INC" BUILD_DIR=/tmp/build-d3d11
cp /tmp/build-d3d11/dist/adreno740_d3d11umd.dll "$OUT/"
llvm-readobj --coff-load-config --coff-exports "$OUT/adreno740_d3d11umd.dll" > /tmp/readobj-d3d11.txt
grep -q -e CHPEMetadataPointer -e DynamicValueRelocTable /tmp/readobj-d3d11.txt
grep -q 'Name: OpenAdapter10_2' /tmp/readobj-d3d11.txt
sha256sum "$OUT"/*
