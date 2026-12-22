#!/bin/bash
# Build dan uji Renzo di simulator Renzo-<peran> (dibuat bila belum ada).
# Pakai: scripts/uji.sh <devops|be|fe|ci> [argumen xcodebuild, misalnya -only-testing:RenzoCoreTests]
set -euo pipefail
cd "$(dirname "$0")/.."

peran=${1:-}
case "$peran" in
  devops) simulator=Renzo-DevOps ;;
  be) simulator=Renzo-BE ;;
  fe) simulator=Renzo-FE ;;
  ci) simulator=Renzo-CI ;;
  *) echo "Pakai: $0 <devops|be|fe|ci> [argumen xcodebuild]" >&2; exit 64 ;;
esac
shift

xcrun simctl list devices available | grep -q " $simulator (" ||
  xcrun simctl create "$simulator" "iPhone 17 Pro Max" >/dev/null

hasil=.build/$peran
log=$hasil/uji.log
mkdir -p "$hasil"
rm -rf "$hasil/uji.xcresult"

status=0
xcodebuild test -project Renzo.xcodeproj -scheme Renzo \
  -destination "platform=iOS Simulator,name=$simulator" \
  -derivedDataPath "$hasil" -resultBundlePath "$hasil/uji.xcresult" \
  "$@" >"$log" 2>&1 || status=$?

grep -E 'error:|✘|Test run with|^\*\* ' "$log" | sort -u || true
echo "Log: $log"
[ "$status" -eq 0 ] || exit "$status"

# xcodebuild tetap "SUCCEEDED" walaupun target uji di skema tidak ditemukan.
if [ $# -eq 0 ]; then
  jalan=$(xcrun xcresulttool get test-results tests --path "$hasil/uji.xcresult")
  for target in RenzoTests RenzoCoreTests RenzoUITests; do
    grep -q "\"name\" : \"$target\"" <<<"$jalan" ||
      { echo "GAGAL: $target tidak ikut diuji" >&2; exit 1; }
  done
fi
