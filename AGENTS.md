# Panduan agent untuk repo Renzo

Dokumen proyek ada di vault Obsidian, bukan di repo: `/Users/admin/Work/Evora Studio/Knowledge/Projects/Renzo/`. Mulai dari `00. Renzo.md`, lalu buka bagian yang diperlukan saja. Aturan umum: `/Users/admin/Work/Evora Studio/Knowledge/Global Standards/06. AI Agent Rules.md`.

- Tulis hanya di wilayah peranmu (`00. Renzo.md` bagian Pembagian peran). Butuh perubahan di wilayah lain, minta ke thread pemiliknya.
- Tanpa worktree. Semua thread bekerja di folder ini, di branch yang sama (`feat/m1`). Jangan membuat worktree, pindah branch, `stash`, `reset`, `restore`, atau `clean`, karena perubahan thread lain ikut kena.
- Commit kecil, hanya berkasmu sendiri: `git add <berkas>` lalu `git commit -m "..." -- <berkas>`. Jangan `git add -A` atau `commit -a`. Bila `index.lock` ada, tunggu lalu ulangi. Conventional Commits.
- Hanya commit kode yang bisa di-build, supaya thread lain tidak terhenti. Hasil build ke `.build/<peran>`, tidak dipakai bersama.
- Merge ke `main` dilakukan DevOps setelah PO setuju.
- Jangan push sampai PO mengabari.
- Data uji selalu palsu. Jangan menulis nama orang, nomor rekening, isi notifikasi asli, kredensial, atau Team ID ke repo dan log.
- Jangan menambah pustaka pihak ketiga tanpa persetujuan PO.
- Jangan klaim selesai tanpa build dan uji yang benar-benar dijalankan.
