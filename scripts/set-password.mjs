// Tetapkan sandi baru untuk satu akun (Manajer atau karyawan). Butuh Node 18+.
// Dipakai terutama saat Manajer lupa sandi: karyawan bisa direset Manajer dari aplikasi,
// tetapi akun Manajer hanya bisa diubah dengan service_role key.
//
// Windows PowerShell (key dan sandi diketik di prompt, tidak tersimpan di riwayat):
//   $env:SUPABASE_URL="https://xxxx.supabase.co"
//   $env:SUPABASE_SERVICE_ROLE_KEY = Read-Host "service_role key"
//   node scripts/set-password.mjs hadi
//
// Beberapa akun sekaligus: node scripts/set-password.mjs shidiq fitri ayu
// Tanpa NEW_PASSWORD: tiap akun mendapat sandi sementara 10 karakter berbeda yang tampil sekali.
// Untuk menentukan sandi sendiri:
//   $env:NEW_PASSWORD = Read-Host "Sandi baru"
//   node scripts/set-password.mjs hadi
//   Remove-Item Env:NEW_PASSWORD
import { randomInt } from 'node:crypto';
import { createClient } from '@supabase/supabase-js';

const url = process.env.SUPABASE_URL, key = process.env.SUPABASE_SERVICE_ROLE_KEY;
const names = [...new Set(process.argv.slice(2).map((u) => u.trim().toLowerCase()).filter(Boolean))];
if (!url || !key) { console.error('Set SUPABASE_URL dan SUPABASE_SERVICE_ROLE_KEY dulu.'); process.exit(1); }
if (!names.length) { console.error('Pakai: node scripts/set-password.mjs <username> [username lain ...]   (contoh: node scripts/set-password.mjs hadi)'); process.exit(1); }

// Tanpa karakter yang mudah tertukar (0/O, 1/l/I), sama dengan reset sandi di aplikasi
const ALPHA = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnpqrstuvwxyz23456789';
const own = process.env.NEW_PASSWORD;
const gen = () => Array.from({ length: 10 }, () => ALPHA[randomInt(ALPHA.length)]).join('');
if (own !== undefined && own.length < 8) { console.error('Sandi minimal 8 karakter.'); process.exit(1); }
if (own !== undefined && own.length > 72) { console.error('Sandi maksimal 72 karakter.'); process.exit(1); }

const sb = createClient(url, key, { auth: { persistSession: false } });
const { data: profs, error: pe } = await sb.from('profiles')
  .select('id,username,full_name,role,active').in('username', names);
if (pe) { console.error('Gagal membaca profiles:', pe.message, '\n(Kunci yang dipakai harus service_role.)'); process.exit(1); }
const found = new Map(profs.map((p) => [p.username, p]));
const missing = names.filter((n) => !found.has(n));
if (missing.length) { console.error('Username tidak ditemukan:', missing.join(', '), '\nTidak ada sandi yang diubah.'); process.exit(1); }

let failed = 0;
for (const n of names) {
  const prof = found.get(n);
  const password = own ?? gen();
  const { error } = await sb.auth.admin.updateUserById(prof.id, { password });
  if (error) { failed++; console.error(`GAGAL ${prof.username}:`, error.message); continue; }
  const peran = prof.role === 'manager' ? 'Manajer' : 'karyawan';
  console.log(`ok ${prof.username} (${prof.full_name}, ${peran})` + (own === undefined ? `  sandi sementara: ${password}` : ''));
  if (prof.active === false) console.log(`   catatan: ${prof.username} NONAKTIF, tetap tidak bisa login sampai diaktifkan kembali.`);
}
if (own === undefined) console.log('Sampaikan sandi langsung ke pemilik akun (jangan lewat grup), lalu minta ia menggantinya di Profil.');
else console.log('Sandi lama tidak berlaku lagi. Minta setiap orang menggantinya di Profil.');
if (failed) { console.error(`${failed} akun gagal diubah.`); process.exit(1); }
