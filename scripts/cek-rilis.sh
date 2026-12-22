#!/bin/bash
# Build Release tanpa tanda tangan, lalu pastikan data contoh tidak ikut masuk app.
# Pakai: scripts/cek-rilis.sh <peran> [Debug]
# Debug dipakai untuk membuktikan pemeriksaannya bekerja: harus GAGAL.
set -euo pipefail
cd "$(dirname "$0")/.."

hasil=.build/${1:?Pakai: $0 <peran> [Debug]}
konfigurasi=${2:-Release}
log=$hasil/rilis.log
mkdir -p "$hasil"

xcodebuild build -project Renzo.xcodeproj -scheme Renzo -configuration "$konfigurasi" \
  -destination 'generic/platform=iOS' -derivedDataPath "$hasil" CODE_SIGNING_ALLOWED=NO \
  >"$log" 2>&1 || { grep 'error:' "$log" | sort -u; echo "Log: $log"; exit 1; }

app=$hasil/Build/Products/$konfigurasi-iphoneos/Renzo.app
# Yang dicari isi datanya, bukan nama berkas: nama berkas ada di simbol debug Release juga.
# Teks di bawah 16 byte ditanam Swift di kode, jadi pakai judul yang panjang.
ketemu=0
for teks in "Minimarket Harapan" "Warung Sederhana" "Toko Sepatu Langkah" "Proyek Freelance" "-contoh"; do
  grep -rqaF -- "$teks" "$app" && { echo "Ada di build $konfigurasi: $teks" >&2; ketemu=1; }
done
[ "$ketemu" -eq 0 ] || { echo "GAGAL: data contoh ikut di build $konfigurasi." >&2; exit 1; }
echo "$konfigurasi bersih dari data contoh."
