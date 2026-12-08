# Sostain Daily — versi Supabase

Struktur: `dist/` = situs statis (deploy ke Vercel). `supabase/` = SQL + Edge Function. `scripts/` = pembuat akun & kunci VAPID.

## Langkah pemasangan (±30 menit)

1. **Proyek Supabase**: buat proyek baru (atau pakai yang ada). Authentication > Providers > Email: matikan "Allow new users to sign up" dan "Confirm email".
2. **Skema**: SQL Editor > jalankan `supabase/01_schema.sql`, lalu `supabase/02_pengumuman_love.sql` (memo dan love), lalu `supabase/02b_profil_aturan.sql` (profil dan aturan rencana minimal 2), lalu `supabase/02c_foto_hasil.sql` (bucket foto hasil). Jika `pg_cron`/`pg_net` belum aktif, aktifkan di Database > Extensions lalu jalankan ulang bagian yang gagal.
3. **Kunci VAPID**: `node scripts/generate-vapid.mjs`. Salin Public key ke `dist/config.js`; simpan Private key.
4. **config.js**: isi `SUPABASE_URL`, `SUPABASE_ANON_KEY` (anon, bukan service_role), `VAPID_PUBLIC_KEY`.
5. **Akun**: `npm install`, lalu
   `SUPABASE_URL=... SUPABASE_SERVICE_ROLE_KEY=... node scripts/seed-users.mjs`
   Hasilnya `passwords-RAHASIA.csv` (36 akun: 3 Manajer + 33 karyawan). Bagikan sandi satu per satu, lalu hapus berkasnya. Username = nama depan huruf kecil (mis. `rina`, `hadi`). Edit `users.csv` dulu jika nama asli berbeda.
6. **Edge Function push**: dengan Supabase CLI:
   ```
   supabase functions deploy send-push --no-verify-jwt
   supabase functions deploy purge-photos --no-verify-jwt
   supabase secrets set VAPID_PUBLIC_KEY=... VAPID_PRIVATE_KEY=... VAPID_SUBJECT=mailto:emailanda@domain WEBHOOK_SECRET=<string-acak-panjang>
   ```
7. **Webhook**: edit `supabase/03_push_webhook.sql` (URL proyek + `WEBHOOK_SECRET` yang sama), jalankan di SQL Editor.
8. **Operasional**: jalankan `supabase/04_operasional.sql` (pengaturan tim, penanda sekali-sehari lintas perangkat, hari libur, cuti/sakit, rekap permanen). Aman dijalankan ulang. Aplikasi tetap berjalan jika file ini belum dijalankan, hanya fitur barunya yang belum aktif.
9. **Balasan komentar**: jalankan `supabase/05_balasan.sql`, lalu deploy ulang fungsi `send-push` (`supabase functions deploy send-push --no-verify-jwt`). Jika Anda menjalankan ulang `03_push_webhook.sql`, jalankan `05_balasan.sql` sesudahnya.
10. **Kelola akun**: jalankan `supabase/06_akun.sql`, lalu `supabase functions deploy admin-users` (tanpa `--no-verify-jwt`).
11. **Manajer ikut mengisi**: jalankan `supabase/07_manajer_isi.sql`.
12. **Memo**: jalankan `supabase/08_memo.sql`, lalu deploy ulang `send-push` (judul notifikasi berubah jadi "Memo dari ...").
8. **Deploy**: folder `dist/` ke Vercel (Framework: Other, tanpa build).

## Menambah Manajer atau karyawan
Tambahkan baris di `users.csv` (role `manager` atau `employee`), lalu jalankan `seed-users.mjs` lagi: akun yang sudah ada dilewati, yang baru dibuat dengan urutan berikutnya. Jumlah Manajer tidak dibatasi 3: popup, filter log komentar, dan penyebut love (n/jumlah Manajer) mengikuti jumlah Manajer yang ada.

## Profil, tautan, dan tautan di catatan
- Ketuk avatar di header untuk mengubah nama, ikon (12 karakter atau otomatis), email kontak, dan kata sandi. Email kontak hanya disimpan sebagai data kontak (terbaca pemilik dan Manajer); login tetap memakai username, karena mengganti email login memerlukan konfirmasi ke alamat lama yang dibuat-buat dan bisa mengunci akun.
- Tombol Bagikan di tiap kartu menyalin atau membagikan tautan ke kartu itu. Tautan tidak publik: penerima harus login, Manajer bisa membuka kartu siapa pun, karyawan hanya kartunya sendiri.
- Tautan http(s) yang ditulis di rencana, hasil, komentar, atau memo otomatis bisa diklik di kartu riwayat.

## Foto pada Hasil Kerja
Setiap catatan hasil (per pekerjaan terencana dan per pekerjaan tambahan) bisa memuat 1 foto. Foto dikecilkan otomatis di HP (sisi terpanjang maks 1280 px, JPEG, sasaran maks 300 KB), disimpan di bucket privat `result-photos`, dan ditampilkan lewat link bertanda tangan 1 jam. Hanya pemilik dan Manajer yang bisa melihat. File dihapus otomatis setelah 7 hari oleh `purge-photos` (jadwal ada di `03_push_webhook.sql`).

## Memo dan Love
- Menu **Memo** (manajer) > Kepada: pilihan **Semua karyawan** (default) menerbitkan *memo*: popup + push ke semua karyawan, lalu tetap tampil di menu **Memo** karyawan sampai masa tayang habis (24 jam, 3 hari, atau 7 hari; maksimal 7 hari). Maksimal 1 memo disematkan (yang baru menggantikan). Semua manajer bisa **Sematkan**, **Perpanjang 7 hari**, atau **Cabut** (dua kali tekan). Isi memo tidak bisa diubah: cabut lalu terbitkan ulang. Tidak masuk kartu Rencana/Hasil. Centang satu atau beberapa nama untuk mengirim *komentar* biasa ke masing-masing.
- Love: tombol di kartu karyawan (Pantauan/Riwayat) khusus Manajer, satu per Manajer per karyawan per hari (maks 3). Karyawan melihat jumlah dan nama pemberi. Love tidak mengirim push.

## Operasional: pengaturan tim, libur, cuti, rekap
- **Pengaturan tim** (Manajer, Profil): saklar sindiran "kosong 3 hari" untuk semua karyawan, dan mode kuis (tiap hari, Senin/Rabu/Jumat, atau mati). Bawaan: sindiran aktif, kuis Senin/Rabu/Jumat. Jika sindiran muncul, kuis hari itu dilewati.
- **Sekali sehari lintas perangkat**: penanda popup (kuis, streak, sindiran) disimpan di tabel `daily_seen` lewat fungsi `seen_today`, jadi ganti HP tidak memunculkan ulang. Dibersihkan setelah 7 hari.
- **Hari libur**: Manajer menambah/menghapus tanggal di Profil. Tanggal itu dilompati seperti Sabtu/Minggu untuk streak dan "kosong 3 hari".
- **Cuti dan sakit**: karyawan mencatat sendiri di Profil (hari ini sampai 30 hari ke depan, tidak bisa mundur). Tidak dihitung untuk streak/sindiran dan tidak masuk hitungan "belum isi" di Pantauan. Manajer melihat label Cuti/Sakit di Pantauan.
- **Rekap permanen**: tabel `daily_summary` diisi otomatis oleh trigger (angka saja: jumlah rencana, terlaksana, tidak terlaksana, tambahan, foto, jam). Tidak ikut dihapus setelah 7 hari. Manajer mengunduh per bulan sebagai CSV (Profil, Ekspor rekap). Isi catatan dan foto tetap dihapus setelah 7 hari. Perkiraan ukuran: sekitar 100 byte per baris, 36 karyawan x 22 hari kerja x 12 bulan kurang dari 1 MB.

## Manajer ikut mengisi rencana dan hasil
Setiap Manajer punya menu **Rencana** dan **Hasil** sendiri, dengan aturan yang sama (kunci pukul 12:00, minimal 2 pekerjaan, foto di hasil, cuti/sakit di Profil). Hak lihat: Manajer melihat rencana dan hasil **semua orang** (karyawan dan Manajer lain) lewat Pantauan (kartu "Status manajer") dan Riwayat, dan bisa memberi komentar dan love ke siapa pun kecuali diri sendiri. Karyawan hanya melihat data **dirinya sendiri**, dan itu dijaga di database (RLS), bukan hanya di tampilan. Komentar dari Manajer lain muncul sebagai penanda angka kecil di menu Rencana/Hasil (komentar hari ini) atau Riwayat (komentar lama), tanpa popup, dan hilang saat dibuka. Manajer tidak bisa membalas, cukup menulis komentar balik. Popup di aplikasi hanya untuk balasan karyawan (belum ada push untuk Manajer). Love untuk karyawan maksimal sebanyak jumlah Manajer, untuk Manajer sebanyak jumlah Manajer dikurangi satu. Streak, sindiran, dan hitungan "belum isi" hanya untuk karyawan. Pengumuman tetap hanya untuk karyawan.

## Kelola akun karyawan (reset sandi dan nonaktifkan)
Manajer membuka Profil, bagian "Kelola akun karyawan", memilih karyawan, lalu:
- **Reset sandi**: sistem membuat sandi sementara 10 karakter yang hanya tampil sekali. Sampaikan langsung ke karyawan (jangan lewat grup), lalu minta ia menggantinya di Profil. Sandi lama langsung tidak berlaku.
- **Nonaktifkan**: untuk karyawan yang keluar atau pindah. Akun tidak bisa masuk lagi, hilang dari Pantauan, daftar penerima, dan hitungan "belum isi". Riwayat 7 hari tetap ada sampai terhapus otomatis, dan akun bisa diaktifkan kembali kapan saja. Sesi yang sedang berjalan bisa bertahan sampai sekitar 1 jam.
- Hanya akun **karyawan** yang bisa diubah di sini. Jika Manajer lupa sandi, reset lewat dashboard Supabase (Authentication > Users). Pastikan selalu ada lebih dari satu Manajer.
- Pemeriksaan peran dilakukan di server (Edge Function), bukan di browser.

## Balasan komentar
Karyawan bisa membalas komentar Manajer: satu balasan per komentar, maksimal 500 karakter, tidak bisa diedit atau dihapus, dan hanya untuk komentar miliknya (bukan pengumuman). Manajer yang menulis komentar mendapat popup saat ada balasan, dan balasan tampil di Pantauan/Riwayat serta tab Komentar. Balasan tidak dikirim sebagai notifikasi push (Manajer belum punya pengaturan push). Untuk membalas lagi, Manajer menulis komentar baru.

## Notifikasi push
- Karyawan mengaktifkan lewat banner "Aktifkan notifikasi" atau menu Akun (ketuk avatar).
- Android/Chrome desktop: berfungsi di browser maupun aplikasi terpasang.
- iPhone/iPad: hanya jika aplikasi dipasang ke Layar Utama (iOS 16.4+) dan dibuka dari ikonnya.
- Pesan sampai saat perangkat online; ditahan maksimal 24 jam.

## Aturan yang dijaga di server
Batas pengisian rencana pukul 12:00 WIB (trigger), karyawan hanya bisa menulis datanya sendiri, hanya Manajer yang bisa berkomentar dan melihat semua karyawan, data otomatis dihapus setelah 7 hari (pukul 00:30 WIB).

## Belum diuji
Antarmuka diuji dengan Supabase tiruan. SQL, Edge Function, pg_net, dan pg_cron belum dijalankan terhadap proyek nyata; uji setelah deploy: kirim satu komentar dan cek Edge Functions > Logs.
