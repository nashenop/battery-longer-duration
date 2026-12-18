#!/usr/bin/env bash
# Build the Magisk module zip from ./module.
set -euo pipefail
cd "$(dirname "$0")"

VER=$(sed -n 's/^version=//p' module/module.prop)
OUT="dist/battery_longer_duration-${VER}.zip"
mkdir -p dist
rm -f "$OUT"

python3 - "$OUT" <<'PY'
import os, sys, zipfile

out = sys.argv[1]
root = "module"
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
    for base, dirs, files in os.walk(root):
        dirs.sort()
        for name in sorted(files):
            full = os.path.join(base, name)
            arc = os.path.relpath(full, root)
            info = zipfile.ZipInfo.from_file(full, arc)
            info.compress_type = zipfile.ZIP_DEFLATED
            with open(full, "rb") as f:
                z.writestr(info, f.read())
print("built", out)
PY
