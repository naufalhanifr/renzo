// node web/uji.js : pemeriksaan isi link.
const assert = require('node:assert');
const { baca } = require('./s/s.js');
const link = (isi, versi = 1) => `#${versi}.` + Buffer.from(JSON.stringify(isi)).toString('base64url');
const baik = ['Makan Malam', '2026-12-26', 100000, 29800000,
  [['Rama', 25000, 0, 0], ['Budi', 25000, 25000, 0]], ['Jago', '1000 0000 0001', 'Rama Contoh']];

assert.equal(baca(link(baik)).tanggal, '26 Des 2026');
assert.equal(baca(link([...baik.slice(0, 5), null])).tujuan, null);
assert.match(baca(link(baik, 2)).galat, /versi/);
for (const rusak of [
  '', '#1.', '#1.%%%', link({}), link(baik.slice(1)), link(['x'.repeat(101), ...baik.slice(1)]),
  link([...baik.slice(0, 4), Array(51).fill(['A', 1, 0, 0]), null]), link([...baik.slice(0, 4), [['A', -1, 0, 0]], null]),
  link(['A', '2026-13-01', ...baik.slice(2)]), link([...baik.slice(0, 5), ['a', 'b']]), '#1.' + 'A'.repeat(20000),
]) assert.ok(baca(rusak).galat, rusak.slice(0, 60));
if (process.argv[2]) assert.equal(baca(new URL(process.argv[2]).hash).galat, undefined, 'link dari app ditolak');
console.log('ok');
