// Buat akun dari users.csv. Butuh Node 18+.
// SUPABASE_URL=https://xxx.supabase.co SUPABASE_SERVICE_ROLE_KEY=... EMAIL_DOMAIN=daily.sostain.id \
//   node scripts/seed-users.mjs
// Hasil: passwords-RAHASIA.csv (bagikan satu per satu ke pemilik, lalu hapus).
import { readFileSync, writeFileSync } from 'node:fs';
import { randomBytes } from 'node:crypto';
import { createClient } from '@supabase/supabase-js';

const url = process.env.SUPABASE_URL, key = process.env.SUPABASE_SERVICE_ROLE_KEY;
const domain = process.env.EMAIL_DOMAIN || 'daily.sostain.id';
if (!url || !key) { console.error('Set SUPABASE_URL dan SUPABASE_SERVICE_ROLE_KEY'); process.exit(1); }
const sb = createClient(url, key, { auth: { persistSession: false } });

const lines = readFileSync(new URL('../users.csv', import.meta.url), 'utf8').trim().split('\n').slice(1);
// Aman dijalankan ulang: akun yang sudah ada dilewati, akun baru mendapat urutan berikutnya.
// Untuk menambah Manajer/karyawan: tambahkan baris di users.csv lalu jalankan skrip ini lagi.
const existing = await sb.from('profiles').select('username,ord');
if (existing.error) { console.error('Gagal membaca profiles (sudah menjalankan 01_schema.sql?)', existing.error.message); process.exit(1); }
const have = new Set(existing.data.map((r) => r.username));
let ord = existing.data.reduce((m, r) => Math.max(m, r.ord), 0);
const out = ['username,full_name,password'];
for (const line of lines) {
  const [username, full_name, role, position] = line.split(',').map((s) => s.trim());
  if (have.has(username)) { console.log('lewati (sudah ada)', username); continue; }
  ord++;
  const password = randomBytes(6).toString('base64url') + '7a';
  const { data, error } = await sb.auth.admin.createUser({
    email: `${username}@${domain}`, password, email_confirm: true,
  });
  if (error) { console.error('GAGAL', username, error.message); continue; }
  const p = await sb.from('profiles').insert({ id: data.user.id, username, full_name, role, position, ord });
  if (p.error) { console.error('PROFIL GAGAL', username, p.error.message); continue; }
  out.push(`${username},${full_name},${password}`);
  console.log('ok', username);
}
writeFileSync('passwords-RAHASIA.csv', out.join('\n') + '\n');
console.log('Selesai. Simpan passwords-RAHASIA.csv dengan aman, jangan di-commit.');
