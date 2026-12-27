'use strict';
// Data link tidak dipercaya: siapa pun bisa membuatnya. Semua ditulis lewat textContent, panjang dan jumlahnya dibatasi.
// Batasnya sama dengan RenzoCore/SplitLink.swift.

const BULAN = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];

// Karakter tak terlihat (kontrol, pembalik arah, lebar nol) dibuang: yang tampil harus sama dengan yang disalin.
// U+200D yang menyambung emoji dipertahankan.
const bersih = (s) => s.replace(/(?!\u200D)[\p{Cc}\p{Cf}\p{Zl}\p{Zp}]/gu, '')
  .replace(/(?<![\p{Extended_Pictographic}\p{Emoji_Modifier}\uFE0F])\u200D|\u200D(?!\p{Extended_Pictographic})/gu, '');

function baca(hash) {
  const cocok = /^#(\d{1,3})\.([A-Za-z0-9_-]{1,12000})$/.exec(hash);
  if (!cocok) return { galat: 'Link ini tidak lengkap atau rusak.' };
  if (cocok[1] !== '1') return { galat: 'Link ini dibuat versi Renzo yang tidak dikenal halaman ini.' };
  const teks = (v, maks) => typeof v === 'string' && [...v].length <= maks;
  const uang = (v) => Number.isSafeInteger(v) && v >= 0 && v <= 10_000_000_000_000;
  try {
    const biner = atob(cocok[2].replace(/-/g, '+').replace(/_/g, '/'));
    const isi = JSON.parse(new TextDecoder('utf-8', { fatal: true }).decode(Uint8Array.from(biner, (c) => c.charCodeAt(0))));
    if (!Array.isArray(isi) || isi.length !== 6) throw 0;
    const [judul, tanggal, total, menit, orang, tujuan] = isi;
    const hari = teks(tanggal, 10) && /^(\d{4})-(0[1-9]|1[0-2])-(0[1-9]|[12]\d|3[01])$/.exec(tanggal);
    // Tanggal yang tidak ada (31 Februari) ikut ditolak.
    const ada = hari && new Date(Date.UTC(hari[1], hari[2] - 1, hari[3])).getUTCDate() === Number(hari[3]);
    const sah = teks(judul, 100) && ada && uang(total) && uang(menit) && menit < 100_000_000
      && Array.isArray(orang) && orang.length >= 1 && orang.length <= 50
      && orang.every((o) => Array.isArray(o) && o.length === 4 && teks(o[0], 40) && uang(o[1]) && uang(o[2]) && (o[3] === 0 || o[3] === 1))
      && (tujuan === null || Array.isArray(tujuan) && tujuan.length === 3 && teks(tujuan[0], 40) && teks(tujuan[1], 40) && teks(tujuan[2], 60));
    if (!sah) throw 0;
    return {
      judul: bersih(judul), tanggal: `${Number(hari[3])} ${BULAN[hari[2] - 1]} ${hari[1]}`, total, menit,
      orang: orang.map(([nama, ...angka]) => [bersih(nama), ...angka]),
      // Di nomor U+200D pun dibuang.
      tujuan: tujuan && [bersih(tujuan[0]), bersih(tujuan[1]).replace(/\u200D/g, ''), bersih(tujuan[2])],
    };
  } catch {
    return { galat: 'Link ini tidak lengkap atau rusak.' };
  }
}

const rupiah = (n) => 'Rp\u00a0' + String(n).replace(/\B(?=(\d{3})+(?!\d))/g, '.');

function tampil() {
  const main = document.getElementById('isi');
  function el(tag, kelas, teks, ...anak) {
    const e = document.createElement(tag);
    if (kelas) e.className = kelas;
    if (teks !== null) e.textContent = teks;
    e.append(...anak.filter(Boolean));
    return e;
  }
  const d = baca(location.hash);
  if (d.galat) return main.replaceChildren(el('h1', '', 'Split Bill'), el('p', '', d.galat));

  const orang = d.orang.map(([nama, bagian, dibayar, ikhlas], i) => {
    let keterangan = i === 0 ? (nama === 'Yang bayar' ? null : 'Yang bayar') : dibayar > 0 && dibayar !== bagian ? 'Bayar ' + rupiah(dibayar) : null;
    let tanda = null;
    if (i > 0) {
      const [kelas, isi] = ikhlas ? ['netral', 'Tidak ditagih']
        : dibayar === 0 ? ['netral', 'Belum bayar']
        : dibayar < bagian ? ['kurang', 'Kurang ' + rupiah(bagian - dibayar)]
        : ['lunas', 'Lunas'];
      tanda = el('span', 'tanda ' + kelas, isi);
    }
    const awal = el('span', 'avatar', ([...nama][0] || '?').toUpperCase());
    awal.setAttribute('aria-hidden', 'true');
    return el('li', 'baris', null, awal,
      el('div', 'nama', null, el('b', '', nama), keterangan && el('small', '', keterangan)),
      el('div', 'angka', null, el('b', '', rupiah(bagian)), tanda));
  });

  let tujuan = null;
  if (d.tujuan) {
    const [bank, nomor, atasNama] = d.tujuan;
    const salin = el('button', '', 'Salin');
    salin.type = 'button';
    salin.setAttribute('aria-live', 'polite');
    salin.addEventListener('click', () => {
      navigator.clipboard.writeText(nomor).then(
        () => { salin.textContent = 'Tersalin'; },
        () => { salin.textContent = 'Gagal, salin manual'; });
    });
    tujuan = el('div', 'kartu tujuan', null,
      el('div', '', null, el('small', '', 'Transfer ke ' + bank), el('b', '', nomor), el('small', '', atasNama)), salin);
  }

  const dibuat = new Date(d.menit * 60000);
  const dua = (n) => String(n).padStart(2, '0');
  const kapan = `${dibuat.getDate()} ${BULAN[dibuat.getMonth()]} ${dibuat.getFullYear()} ${dua(dibuat.getHours())}.${dua(dibuat.getMinutes())}`;
  document.title = d.judul + ' · Split Bill';
  main.replaceChildren(...[
    el('h1', '', d.judul),
    el('p', 'sub', `${d.tanggal} · Total ${rupiah(d.total)}`),
    el('ul', 'kartu', null, ...orang),
    tujuan,
    el('p', 'sub', 'Siapa pun bisa membuat halaman ini dan Renzo tidak memeriksa isinya. Sebelum transfer, pastikan nomornya langsung ke temanmu.'),
    el('p', 'sub', `Status saat link ini dibuat, ${kapan}.`),
  ].filter(Boolean));
}

if (typeof document !== 'undefined') {
  tampil();
  addEventListener('hashchange', tampil);
} else {
  module.exports = { baca };
}
