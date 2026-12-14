# Sostain Daily — versi Supabase

Struktur: `dist/` = situs statis (deploy ke Vercel). `supabase/` = SQL + Edge Function. `scripts/` = pembuat akun & kunci VAPID.

## Langkah pemasangan (±30 menit)

Semua perintah dijalankan dari folder repo ini. Supabase CLI dipakai lewat `npx supabase` (tidak perlu dipasang global).

1. **Proyek Supabase**: buat proyek (region Singapore, Enable Data API dicentang). Lalu Authentication > Sign In / Providers > Email: matikan **Allow new users to sign up** dan **Confirm email**.
2. **Database (migrasi, bukan SQL manual)**:
   ```
   npm install
   npx supabase login
   npx supabase init            # sekali saja, membuat supabase/config.toml (jawab N untuk pertanyaan VS Code/IntelliJ)
   npx supabase link --project-ref <PROJECT_REF>
   npx supabase db push --remote   # menerapkan semua berkas di supabase/migrations berurutan
   ```
   Supabase CLI v3 mengarah ke database lokal (Docker) secara bawaan; `--remote` membuatnya mengarah ke proyek yang di-link. Pastikan baris `Target:` menyebut proyek Anda, lalu pilih **Yes** (panah kiri) pada konfirmasi. Bila perintah lain juga menampilkan `Target: local stack`, tambahkan `--remote` juga. Di Windows PowerShell, bila muncul `running scripts is disabled`, jalankan sekali `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned`.
   `<PROJECT_REF>` adalah bagian `xxxx` dari `https://xxxx.supabase.co`. Jika `db push` menolak karena `pg_cron`/`pg_net`, aktifkan keduanya di Database > Extensions lalu ulangi. `db push` hanya menjalankan migrasi yang belum pernah dijalankan, jadi aman diulang. Jangan menjalankan berkas migrasi lewat SQL Editor.
3. **Kunci VAPID**: `node scripts/generate-vapid.mjs`. Public key untuk langkah 4 dan 6; Private key hanya untuk langkah 6 (jangan dibagikan).
4. **dist/config.js**: isi `SUPABASE_URL`, `SUPABASE_ANON_KEY` (anon/publishable, **bukan** service_role), `VAPID_PUBLIC_KEY`. (`config.js` di akar repo hanya contoh; yang dipakai situs adalah `dist/config.js`.)
5. **Akun**: periksa `users.csv` (kolom `role` hanya `manager` atau `employee`; jabatan ditulis di kolom `position`), lalu
   ```
   SUPABASE_URL=https://xxxx.supabase.co SUPABASE_SERVICE_ROLE_KEY=... node scripts/seed-users.mjs
   ```
   Skrip memeriksa `users.csv` dulu dan berhenti tanpa membuat apa pun bila ada baris salah. Hasilnya `passwords-RAHASIA-<waktu>.csv` berisi akun yang baru dibuat. Bagikan sandi satu per satu, lalu hapus berkasnya. Username login = kolom `username` (huruf kecil).
6. **Edge Function dan secret**:
   ```
   npx supabase functions deploy send-push --no-verify-jwt
   npx supabase functions deploy purge-photos --no-verify-jwt
   npx supabase functions deploy admin-users
   npx supabase secrets set VAPID_PUBLIC_KEY=... VAPID_PRIVATE_KEY=... VAPID_SUBJECT=mailto:emailanda@domain WEBHOOK_SECRET=<string-acak-panjang>
   ```
   `admin-users` sengaja TANPA `--no-verify-jwt` (fungsi ini mewajibkan pengguna login lalu memeriksa perannya).
7. **Webhook push**: salin isi `setup/push_config.sql` ke SQL Editor, ganti URL proyek dan `WEBHOOK_SECRET` (harus sama dengan langkah 6), lalu jalankan SEKALI. Jangan commit nilai aslinya ke Git. Fungsi pemicunya sudah ada di migrasi; berkas ini hanya mengisi konfigurasi rahasia. Tanpa langkah ini aplikasi tetap jalan, hanya push dan penghapusan foto otomatis yang tidak aktif.
8. **Deploy situs**: folder `dist/` ke Vercel (Framework: Other, tanpa build).
9. **Uji**: masuk sebagai Manajer dan karyawan, kirim satu komentar lalu cek Edge Functions > send-push > Logs, unggah satu foto hasil, dan pastikan Integrations > Cron berisi `sostain-purge`, `sostain-purge-misc`, `sostain-purge-photos`.

## Menambah Manajer atau karyawan
Sandi awal yang sama untuk semua akun baru: jalankan `$env:DEFAULT_PASSWORD = Read-Host "Sandi awal"` sebelum `seed-users.mjs` (minimal 8 karakter; akun yang sudah ada tidak diubah; jangan tulis nilainya di repo karena repo ini publik). Untuk akun lama, `scripts/set-password.mjs` menerima beberapa username sekaligus, misalnya `node scripts/set-password.mjs shidiq fitri`.

Tambahkan baris di `users.csv` (role `manager` atau `employee`), lalu jalankan `seed-users.mjs` lagi: akun yang sudah ada dilewati, yang baru dibuat dengan urutan berikutnya dan sandinya ditulis ke berkas `passwords-RAHASIA-<waktu>.csv` yang baru (berkas lama tidak ditimpa). Jumlah Manajer tidak dibatasi 3: popup, filter log komentar, dan penyebut love (n/jumlah Manajer) mengikuti jumlah Manajer yang ada.

## Profil, tautan, dan tautan di catatan
- Ketuk avatar di header untuk mengubah nama, ikon (12 karakter atau otomatis), email kontak, dan kata sandi. Email kontak hanya disimpan sebagai data kontak (terbaca pemilik dan Manajer); login tetap memakai username, karena mengganti email login memerlukan konfirmasi ke alamat lama yang dibuat-buat dan bisa mengunci akun.
- Tombol Bagikan di tiap kartu menyalin atau membagikan tautan ke kartu itu. Tautan tidak publik: penerima harus login, Manajer bisa membuka kartu siapa pun, karyawan hanya kartunya sendiri.
- Tautan http(s) yang ditulis di rencana, hasil, komentar, atau memo otomatis bisa diklik di kartu riwayat.

## Foto pada Hasil Kerja
Setiap catatan hasil (per pekerjaan terencana dan per pekerjaan tambahan) bisa memuat 1 foto. Foto dikecilkan otomatis di HP (sisi terpanjang maks 1280 px, JPEG, sasaran maks 300 KB), disimpan di bucket privat `result-photos`, dan ditampilkan lewat link bertanda tangan 1 jam. Hanya pemilik dan Manajer yang bisa melihat. File dihapus otomatis setelah 7 hari oleh `purge-photos` (jadwal ada di migrasi `..._push_trigger.sql`, butuh langkah 7).

## Foto: cap Kamera, label Galeri, dan Lokasi
- Foto dari tombol **Kamera** diberi pita cap "Kamera · tanggal jam WIB" di bagian bawah gambar. Jamnya dari server (fungsi `server_now()`, migrasi `20261208000014`), bukan jam HP. Bila fungsi tidak terjangkau, jam HP dipakai dan ditandai "(jam HP)".
- Foto dari **Galeri** diberi cap "Galeri" (tanpa jam) dan label Galeri di aplikasi.
- Tombol **Lokasi** merekam posisi saat ditekan (koordinat dibulatkan, ada akurasi dalam meter) dan menampilkan tautan Google Maps. Opsional, dan hanya terlihat oleh yang bersangkutan dan manajer (aturan baca `daily_logs`). Data tersimpan di `result_marks`/`result_extras` dan ikut terhapus setelah 7 hari.
- Batasan: cap dan label dibuat oleh aplikasi di HP, jadi bukan bukti anti-curang. Di sebagian HP, input "Kamera" bisa jatuh ke pemilih galeri; perlu dicek di HP karyawan.

## Memo dan Love
- Menu **Memo** (manajer) > Kepada: pilihan **Semua karyawan** (default) menerbitkan *memo*: popup + push ke semua karyawan, lalu tetap tampil di menu **Memo** karyawan sampai masa tayang habis (24 jam, 3 hari, atau 7 hari; maksimal 7 hari). Maksimal 1 memo disematkan (yang baru menggantikan). Semua manajer bisa **Sematkan**, **Perpanjang 7 hari**, atau **Cabut** (dua kali tekan). Isi memo tidak bisa diubah: cabut lalu terbitkan ulang. Tidak masuk kartu Rencana/Hasil. Centang satu atau beberapa nama untuk mengirim *komentar* biasa ke masing-masing.
- Love: tombol di kartu karyawan (Pantauan/Riwayat) khusus Manajer, satu per Manajer per karyawan per hari (maks = jumlah Manajer). Karyawan melihat jumlah dan nama pemberi. Love tidak mengirim push.

## Operasional: pengaturan tim, libur, cuti, rekap
- **Pengaturan tim** (Manajer, Profil): saklar sindiran "kosong 3 hari" untuk semua karyawan, dan mode kuis (tiap hari, Senin/Rabu/Jumat, atau mati). Bawaan: sindiran aktif, kuis Senin/Rabu/Jumat. Jika sindiran muncul, kuis hari itu dilewati.
- **Sekali sehari lintas perangkat**: penanda popup (kuis, streak, sindiran) disimpan di tabel `daily_seen` lewat fungsi `seen_today`, jadi ganti HP tidak memunculkan ulang. Dibersihkan setelah 7 hari.
- **Hari libur**: Manajer menambah/menghapus tanggal di Profil. Tanggal itu dilompati seperti Sabtu/Minggu untuk streak dan "kosong 3 hari".
- **Kabar tim** (menu Akun, bagian "Beri kabar"): jenis Cuti, Sakit, WFH, Dinas/bertemu pihak lain, dan Terlambat. Cuti dan sakit membebaskan dari mengisi (tidak dihitung streak, sindiran, atau "belum isi"). WFH, dinas, dan terlambat hanya kabar (keterangan opsional hanya untuk dinas): karyawan tetap wajib mengisi rencana sebelum 12:00. Persetujuan WFH oleh HR di luar aplikasi. Terlambat hanya untuk hari ini (jam perkiraan tiba dan alasan Macet/Urusan lain/Lainnya). Satu hari satu kabar. Manajer melihat kartu "Kabar tim" di Pantauan (tab Hari ini dan Mendatang); alasan hanya terlihat manajer, karyawan hanya melihat kabarnya sendiri.
- **Penyimpanan kabar**: rincian (alasan, jam tiba, keterangan) WFH/dinas/terlambat dihapus otomatis setelah 7 hari, cuti/sakit 60 hari. Kolom "Kabar" di CSV (Cuti/Sakit/WFH/Dinas, tanpa alasan) tersimpan permanen di `daily_summary.kabar`. Terlambat tidak masuk CSV dan frekuensinya tidak dihitung. Perlu migrasi `20261208000013_kabar_tim.sql`.
- **Rekap permanen**: tabel `daily_summary` diisi otomatis oleh trigger (angka saja: jumlah rencana, terlaksana, tidak terlaksana, tambahan, foto, jam). Tidak ikut dihapus setelah 7 hari. Manajer mengunduh per bulan sebagai CSV (Profil, Ekspor rekap). Isi catatan dan foto tetap dihapus setelah 7 hari. Perkiraan ukuran: sekitar 100 byte per baris, 36 karyawan x 22 hari kerja x 12 bulan kurang dari 1 MB.

## Manajer ikut mengisi rencana dan hasil
Setiap Manajer punya menu **Rencana** dan **Hasil** sendiri, dengan aturan yang sama (kunci pukul 12:00, minimal 2 pekerjaan, foto di hasil, cuti/sakit di Profil). Hak lihat: Manajer melihat rencana dan hasil **semua orang** (karyawan dan Manajer lain) lewat Pantauan (kartu "Status manajer") dan Riwayat, dan bisa memberi komentar dan love ke siapa pun kecuali diri sendiri. Karyawan hanya melihat data **dirinya sendiri**, dan itu dijaga di database (RLS), bukan hanya di tampilan. Komentar dari Manajer lain muncul sebagai penanda angka kecil di menu Rencana/Hasil (komentar hari ini) atau Riwayat (komentar lama), tanpa popup, dan hilang saat dibuka. Manajer tidak bisa membalas, cukup menulis komentar balik. Popup di aplikasi hanya untuk balasan karyawan (belum ada push untuk Manajer). Love untuk karyawan maksimal sebanyak jumlah Manajer, untuk Manajer sebanyak jumlah Manajer dikurangi satu. Streak, sindiran, dan hitungan "belum isi" hanya untuk karyawan. Pengumuman tetap hanya untuk karyawan.

## Kelola akun karyawan (reset sandi dan nonaktifkan)
Manajer membuka Profil, bagian "Kelola akun karyawan", memilih karyawan, lalu:
- **Reset sandi**: sistem membuat sandi sementara 10 karakter yang hanya tampil sekali. Sampaikan langsung ke karyawan (jangan lewat grup), lalu minta ia menggantinya di Profil. Sandi lama langsung tidak berlaku.
- **Nonaktifkan**: untuk karyawan yang keluar atau pindah. Akun tidak bisa masuk lagi, hilang dari Pantauan, daftar penerima, dan hitungan "belum isi". Riwayat 7 hari tetap ada sampai terhapus otomatis, dan akun bisa diaktifkan kembali kapan saja. Sesi yang sedang berjalan bisa bertahan sampai sekitar 1 jam.
- Hanya akun **karyawan** yang bisa diubah di sini. Pastikan selalu ada lebih dari satu Manajer.
- **Manajer lupa sandi**: jalankan `scripts/set-password.mjs` dari folder repo (butuh service_role key). Jangan memakai tombol "Send password recovery" atau "Send magic link" di dashboard Supabase: email login (`...@daily.sostain.id`) hanya pengenal, bukan kotak surat sungguhan. Di Windows PowerShell:
  ```
  $env:SUPABASE_URL="https://xxxx.supabase.co"
  $env:SUPABASE_SERVICE_ROLE_KEY = Read-Host "service_role key"
  node scripts/set-password.mjs hadi
  ```
  Tanpa pengaturan lain, skrip membuat sandi sementara 10 karakter yang tampil sekali; sampaikan langsung ke pemiliknya lalu minta ia menggantinya di Profil. Untuk menentukan sandi sendiri, jalankan `$env:NEW_PASSWORD = Read-Host "Sandi baru"` sebelum skrip (minimal 8 karakter), lalu `Remove-Item Env:NEW_PASSWORD` sesudahnya. Skrip ini juga bisa dipakai untuk akun karyawan.
- Sandi tidak bisa dilihat oleh siapa pun (disimpan sebagai hash). Yang bisa dilakukan hanya menetapkan sandi baru.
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
Antarmuka diuji dengan Supabase tiruan. Migrasi sudah diuji berurutan di Postgres 16 dengan tiruan skema auth/storage/cron/net (termasuk RLS per peran), tetapi Edge Function, policy Storage, pg_net, dan pg_cron belum dijalankan terhadap proyek nyata; uji setelah deploy: kirim satu komentar dan cek Edge Functions > Logs.

## Mengubah database sesudah dipakai (alur kerja migrasi)
Jangan edit tabel lewat SQL Editor atau berkas lama. Setiap perubahan = satu berkas migrasi baru:
1. `npx supabase migration new nama_perubahan` membuat `supabase/migrations/<waktu>_nama_perubahan.sql`.
2. Tulis perubahan di berkas itu (tabel, kolom, policy, trigger). Tulis yang bisa diulang aman bila memungkinkan (`if not exists`, `create or replace`).
3. `npx supabase db push --remote` menerapkannya ke proyek yang sudah di-link. Simpan berkas di Git supaya riwayat perubahan terlacak.
4. Jangan pernah mengubah berkas migrasi yang sudah di-push. Koreksi dengan migrasi baru.
5. Bila terlanjur mengubah lewat dashboard: `npx supabase db pull` menarik perubahan itu menjadi berkas migrasi.
Disarankan juga mencoba migrasi di proyek Supabase kedua (staging, gratis) sebelum ke proyek yang dipakai tim.

Jika proyek Supabase Anda sudah terlanjur diisi lewat SQL manual lama: jangan `db push` ke sana. Jalankan `npx supabase db pull` untuk menjadikan keadaan sekarang sebagai migrasi dasar, lalu ikuti alur di atas. Berkas SQL lama sudah dipindahkan dan tidak perlu dijalankan lagi.

## Catatan saat membuat proyek Supabase baru
- **Enable Data API: harus dicentang** (aplikasi memakai API ini).
- "Grant API access to new tables automatically" dan "Enable RLS on new tables automatically" boleh dicentang atau dibiarkan kosong: migrasi sudah mengaktifkan RLS dan memberi hak akses secara eksplisit untuk `authenticated` (`..._grants.sql`) dan `service_role` (`..._grants_service_role.sql`). Hak akses tabel hanya membuka pintu; baris mana yang boleh dibaca tetap ditentukan RLS.
- **Integrasi GitHub**: boleh dikosongkan saat membuat proyek, lalu dihubungkan belakangan lewat Project Settings > Integrations setelah `db push` pertama berhasil. Bila dihubungkan, folder `supabase/` (termasuk `config.toml` dari `supabase init`) harus berada di akar repo, dan setiap push ke cabang produksi akan menerapkan migrasi baru otomatis.
