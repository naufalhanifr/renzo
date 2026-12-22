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

# File shortcut berhenti bisa diimpor saat sertifikat tanda tangannya habis.
# Perbarui dengan scripts/buat-shortcut.py lalu salin ke Renzo/Shortcuts/.
sisa=${SISA_HARI:-90}
for file in "$app"/*.shortcut; do
  [ -f "$file" ] || { echo "GAGAL: tidak ada file shortcut di app." >&2; exit 1; }
  panjang=$(od -An -tu4 -j8 -N4 "$file" | tr -d ' ')
  dd if="$file" bs=1 skip=12 count="$panjang" 2>/dev/null |
    plutil -extract SigningCertificateChain.0 raw -o - - | base64 -d |
    openssl x509 -inform der -noout -checkend $((sisa * 86400)) >/dev/null ||
    { echo "GAGAL: tanda tangan ${file##*/} sisa kurang dari $sisa hari." >&2; exit 1; }
done
echo "Tanda tangan shortcut masih lebih dari $sisa hari."
