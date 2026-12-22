#!/bin/bash
# Build Release tanpa tanda tangan, lalu pastikan data contoh tidak ikut masuk app.
# Pakai: scripts/cek-rilis.sh <peran>
set -euo pipefail
cd "$(dirname "$0")/.."

hasil=.build/${1:?Pakai: $0 <peran>}
log=$hasil/rilis.log
mkdir -p "$hasil"

xcodebuild build -project Renzo.xcodeproj -scheme Renzo -configuration Release \
  -destination 'generic/platform=iOS' -derivedDataPath "$hasil" CODE_SIGNING_ALLOWED=NO \
  >"$log" 2>&1 || { grep 'error:' "$log" | sort -u; echo "Log: $log"; exit 1; }

app=$hasil/Build/Products/Release-iphoneos/Renzo.app
if grep -rqaiE 'ContohData|-contoh' "$app"; then
  echo "GAGAL: data contoh ikut di build Release:" >&2
  grep -rlaiE 'ContohData|-contoh' "$app" >&2
  exit 1
fi
echo "Release bersih dari data contoh."
