// Tetapkan sandi baru untuk satu akun (Manajer atau karyawan). Butuh Node 18+.
// Dipakai terutama saat Manajer lupa sandi: karyawan bisa direset Manajer dari aplikasi,
// tetapi akun Manajer hanya bisa diubah dengan service_role key.
//
// Windows PowerShell (key dan sandi diketik di prompt, tidak tersimpan di riwayat):
//   $env:SUPABASE_URL="https://xxxx.supabase.co"
//   $env:SUPABASE_SERVICE_ROLE_KEY = Read-Host "service_role key"
//   node scripts/set-password.mjs hadi
//
// Tanpa NEW_PASSWORD: dibuat sandi sementara 10 karakter yang tampil sekali.
// Untuk menentukan sandi sendiri:
//   $env:NEW_PASSWORD = Read-Host "Sandi baru"
//   node scripts/set-password.mjs hadi
//   Remove-Item Env:NEW_PASSWORD
import { randomInt } from 'node:crypto';
import { createClient } from '@supabase/supabase-js';

const url = process.env.SUPABASE_URL, key = process.env.SUPABASE_SERVICE_ROLE_KEY;
const username = (process.argv[2] || '').trim().toLowerCase();
if (!url || !key) { console.error('Set SUPABASE_URL dan SUPABASE_SERVICE_ROLE_KEY dulu.'); process.exit(1); }
if (!username) { console.error('Pakai: node scripts/set-password.mjs <username>   (contoh: node scripts/set-password.mjs hadi)'); process.exit(1); }

// Tanpa karakter yang mudah tertukar (0/O, 1/l/I), sama dengan reset sandi di aplikasi
const ALPHA = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnpqrstuvwxyz23456789';
const own = process.env.NEW_PASSWORD;
const password = own ?? Array.from({ length: 10 }, () => ALPHA[randomInt(ALPHA.length)]).join('');
if (password.length < 8) { console.error('Sandi minimal 8 karakter.'); process.exit(1); }
if (password.length > 72) { console.error('Sandi maksimal 72 karakter.'); process.exit(1); }

const sb = createClient(url, key, { auth: { persistSession: false } });
const { data: prof, error: pe } = await sb.from('profiles')
  .select('id,username,full_name,role,active').eq('username', username).maybeSingle();
if (pe) { console.error('Gagal membaca profiles:', pe.message, '\n(Kunci yang dipakai harus service_role.)'); process.exit(1); }
if (!prof) { console.error(`Username "${username}" tidak ditemukan.`); process.exit(1); }

const { error } = await sb.auth.admin.updateUserById(prof.id, { password });
if (error) { console.error('Gagal mengubah sandi:', error.message); process.exit(1); }

const peran = prof.role === 'manager' ? 'Manajer' : 'karyawan';
console.log(`Sandi ${prof.full_name} (${prof.username}, ${peran}) sudah diganti. Sandi lama tidak berlaku lagi.`);
if (!own) {
  console.log(`Sandi sementara: ${password}`);
  console.log('Sampaikan langsung ke pemilik akun (jangan lewat grup), lalu minta ia menggantinya di Profil.');
}
if (prof.active === false) console.log('Catatan: akun ini NONAKTIF, jadi tetap tidak bisa login sampai diaktifkan kembali.');
