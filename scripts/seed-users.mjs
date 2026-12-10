// Buat akun dari users.csv. Butuh Node 18+.
// SUPABASE_URL=https://xxx.supabase.co SUPABASE_SERVICE_ROLE_KEY=... EMAIL_DOMAIN=daily.sostain.id \
//   node scripts/seed-users.mjs
// Hasil: passwords-RAHASIA-<waktu>.csv berisi akun yang BARU dibuat pada jalankan ini
// (bagikan satu per satu ke pemilik, lalu hapus). Berkas lama tidak ditimpa.
// Opsional DEFAULT_PASSWORD (min. 8 karakter): semua akun BARU memakai sandi ini, bukan sandi acak.
// Akun yang sudah ada tidak diubah. Jangan tulis nilainya di repo; isi lewat Read-Host di PowerShell.
import { readFileSync, writeFileSync } from 'node:fs';
import { randomBytes } from 'node:crypto';
import { createClient } from '@supabase/supabase-js';

const url = process.env.SUPABASE_URL, key = process.env.SUPABASE_SERVICE_ROLE_KEY;
const domain = process.env.EMAIL_DOMAIN || 'daily.sostain.id';
if (!url || !key) { console.error('Set SUPABASE_URL dan SUPABASE_SERVICE_ROLE_KEY'); process.exit(1); }
const defaultPw = process.env.DEFAULT_PASSWORD;
if (defaultPw !== undefined && (defaultPw.length < 8 || defaultPw.length > 72)) {
  console.error('DEFAULT_PASSWORD harus 8 sampai 72 karakter.'); process.exit(1);
}
const sb = createClient(url, key, { auth: { persistSession: false } });

const ROLES = new Set(['manager', 'employee']);
const lines = readFileSync(new URL('../users.csv', import.meta.url), 'utf8')
  .replace(/\r/g, '').trim().split('\n').slice(1).filter((l) => l.trim());

// Periksa seluruh berkas dulu: jangan membuat sebagian akun lalu berhenti di tengah.
const rows = [], bad = [], seen = new Set();
lines.forEach((line, i) => {
  const [u = '', full_name = '', r = '', position = ''] = line.split(',').map((s) => s.trim());
  const username = u.toLowerCase().replace(/\s+/g, '');
  const role = r.toLowerCase();
  const n = i + 2;
  if (!/^[a-z0-9._-]{2,30}$/.test(username)) bad.push(`baris ${n}: username "${u}" tidak valid (huruf kecil/angka/titik/strip, 2-30 karakter)`);
  else if (seen.has(username)) bad.push(`baris ${n}: username "${username}" ganda`);
  if (!full_name) bad.push(`baris ${n}: nama lengkap kosong`);
  if (!ROLES.has(role)) bad.push(`baris ${n}: role "${r}" harus manager atau employee (jabatan ditulis di kolom position)`);
  seen.add(username);
  rows.push({ username, full_name, role, position: position || null });
});
if (bad.length) { console.error('users.csv perlu diperbaiki:\n  ' + bad.join('\n  ')); process.exit(1); }

// Aman dijalankan ulang: akun yang sudah ada dilewati, akun baru mendapat urutan berikutnya.
const existing = await sb.from('profiles').select('username,ord');
if (existing.error) {
  console.error('Gagal membaca profiles:', existing.error.message,
    '\n(Sudah menjalankan "npx supabase db push"? Kunci yang dipakai harus service_role.)');
  process.exit(1);
}
const have = new Set(existing.data.map((r) => r.username));
let ord = existing.data.reduce((m, r) => Math.max(m, r.ord), 0);
const out = ['username,full_name,password'];
let failed = 0;
for (const { username, full_name, role, position } of rows) {
  if (have.has(username)) { console.log('lewati (sudah ada)', username); continue; }
  const password = defaultPw ?? randomBytes(6).toString('base64url') + '7a';
  const { data, error } = await sb.auth.admin.createUser({
    email: `${username}@${domain}`, password, email_confirm: true,
  });
  if (error) {
    failed++;
    console.error('GAGAL', username, error.message,
      /already|registered|exists/i.test(error.message)
        ? '\n  -> akun login sudah ada tanpa profil. Hapus di Authentication > Users, lalu jalankan lagi.' : '');
    continue;
  }
  const p = await sb.from('profiles').insert({ id: data.user.id, username, full_name, role, position, ord: ord + 1 });
  if (p.error) {
    failed++;
    // Batalkan akun login supaya tidak tertinggal akun tanpa profil.
    await sb.auth.admin.deleteUser(data.user.id);
    console.error('PROFIL GAGAL (akun login dibatalkan)', username, p.error.message);
    continue;
  }
  ord++;
  out.push(`${username},${full_name},${password}`);
  console.log('ok', username);
}
if (out.length > 1) {
  const file = `passwords-RAHASIA-${new Date().toISOString().replace(/[:.]/g, '-')}.csv`;
  writeFileSync(file, out.join('\n') + '\n', { mode: 0o600 });
  console.log(`Selesai: ${out.length - 1} akun baru. Simpan ${file} dengan aman, jangan di-commit.`);
  if (defaultPw !== undefined) console.log('Semua akun baru memakai DEFAULT_PASSWORD. Minta setiap orang menggantinya di Profil.');
} else {
  console.log('Tidak ada akun baru.');
}
if (failed) { console.error(`${failed} akun gagal dibuat.`); process.exit(1); }
