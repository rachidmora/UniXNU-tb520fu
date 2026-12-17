#!/usr/bin/env bash
# Report which stock firmware pieces named by the TB520FU .inc/.fdf files exist in a uefiextract dump.
# Usage: check-modules.sh <uefi_a.img.dump>   (read-only)
set -u
dump=${1:?usage: $0 dump-dir}
pkg="$(cd "$(dirname "$0")" && pwd)/Platforms/Lenovo/tb520fuPkg"
missing=0; found=0
while IFS= read -r ref; do
  name=$(basename "$ref"); name=${name%%-section*}; name=${name%.inf}; name=${name%.efi}
  if find "$dump" \( -name "* $name" -o -name "* $name.efi" -o -name "* $name.inf" \) -print -quit | grep -q .; then
    found=$((found+1))
  else
    missing=$((missing+1)); echo "MISSING: $ref"
  fi
done < <(grep -rhoE 'Binaries/tb520fu/[^ ]+' "$pkg"/Include "$pkg"/*.fdf "$pkg"/*.dsc | sort -u | sed 's#Binaries/tb520fu/##')
echo "found=$found missing=$missing"
