# Panduan agent untuk repo Renzo

Dokumen proyek ada di vault Obsidian, bukan di repo: `/Users/admin/Work/Evora Studio/Knowledge/Projects/Renzo/`. Mulai dari `00. Renzo.md`, lalu buka bagian yang diperlukan saja. Aturan umum: `/Users/admin/Work/Evora Studio/Knowledge/Global Standards/06. AI Agent Rules.md`.

- Tulis hanya di wilayah peranmu (`00. Renzo.md` bagian Pembagian peran). Butuh perubahan di wilayah lain, minta ke thread pemiliknya.
- Tanpa worktree. Semua thread bekerja di folder ini, di branch `main`. Jangan membuat worktree, pindah branch, `stash`, `reset`, `restore`, atau `clean`, karena perubahan thread lain ikut kena.
- Commit kecil, hanya berkasmu sendiri: `git add <berkas>` lalu `git commit -m "..." -- <berkas>`. Jangan `git add -A` atau `commit -a`. Bila `index.lock` ada, tunggu lalu ulangi. Conventional Commits.
- Hanya commit kode yang bisa di-build, supaya thread lain tidak terhenti. Hasil build ke `.build/<peran>`, tidak dipakai bersama.
- Hanya ada branch `main`; tidak ada branch lain dan tidak ada merge.
- Repo ini publik. Hanya DevOps yang push, dengan SHA persis (`git push origin <SHA>:refs/heads/main`) sesudah SE bersih, QA lulus, dan PO memerintahkan, tidak pernah `--mirror` atau `--force`. Sebelum push, periksa isi commit: tanpa nama orang, nomor rekening, Team ID, UDID, kredensial, atau tangkapan layar pribadi.
- Data uji selalu palsu. Jangan menulis nama orang, nomor rekening, isi notifikasi asli, kredensial, atau Team ID ke repo dan log.
- Jangan menambah pustaka pihak ketiga tanpa persetujuan PO.
- Jangan klaim selesai tanpa build dan uji yang benar-benar dijalankan.
