#!/bin/bash
# Build Renzo Release bertanda tangan lalu pasang ke iPhone yang sudah dipasangkan.
# Memasang di atas versi lama, jadi data di HP tetap ada. Jangan hapus app-nya dulu.
# Pakai: scripts/pasang.sh [--build-saja]
# Butuh Config/Local.xcconfig (contoh: Config/Local.example.xcconfig).
set -euo pipefail
cd "$(dirname "$0")/.."

grep -qE '^DEVELOPMENT_TEAM *= *[A-Z0-9]{10}' Config/Local.xcconfig 2>/dev/null ||
  { echo "Isi Team ID di Config/Local.xcconfig dulu." >&2; exit 1; }
team=$(sed -nE 's/^DEVELOPMENT_TEAM *= *([A-Z0-9]{10}).*/\1/p' Config/Local.xcconfig | head -1)

hasil=.build/pasang
log=$hasil/pasang.log
mkdir -p "$hasil"

udid=$(xcrun devicectl list devices --json-output - 2>/dev/null | jq -r '
  [.result.devices[].properties
   | select(.connection.transportType != "sameMachine" and .connection.pairingState == "paired"
            and .hardware.productFamily == "iPhone")
   | .hardware.udid] | if length == 1 then .[0] else empty end')
[ -n "$udid" ] || { echo "Harus ada tepat satu iPhone yang dipasangkan dan terhubung." >&2; exit 1; }

# Log memuat Team ID dan UDID, jadi hanya ringkasan tersamar yang ditampilkan.
# Baris destinasi xcodebuild memuat id dan nama perangkat lain (misalnya Mac ini), jadi `id:`, `name:`, UUID,
# Team ID dari Local.xcconfig, dan nama folder di /Users ikut disamarkan.
ringkas() { grep -E 'error:|^\*\* ' "$log" | sed -E "s/$udid/<udid>/g; s/$team/<team>/g; s/id:[^,} ]+/id:<id>/g; s/name:[^,}]+/name:<nama>/g; s#/Users/[^/ ]+#/Users/<nama>#g; s/[0-9A-Fa-f]{8}-[0-9A-Fa-f-]{8,}/<id>/g; s/[^ ]+@[^ ]+/<email>/g; s/\"[^\"]*\"/\"…\"/g; s/\([A-Z0-9]{10}\)/(…)/g" | sort -u || true; }

xcodebuild build -project Renzo.xcodeproj -scheme Renzo -configuration Release -destination "id=$udid" \
  -derivedDataPath "$hasil" -allowProvisioningUpdates -allowProvisioningDeviceRegistration \
  >"$log" 2>&1 || { ringkas; echo "Log: $log"; exit 1; }
ringkas
[ "${1:-}" = --build-saja ] && exit 0

xcrun devicectl device install app --device "$udid" \
  "$hasil/Build/Products/Release-iphoneos/Renzo.app" >>"$log" 2>&1 ||
  { echo "Pemasangan gagal. Log: $log" >&2; exit 1; }
echo "Renzo terpasang."
