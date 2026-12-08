-- Status akun: aktif / nonaktif. Perubahan status dan reset sandi dilakukan Manajer
-- lewat Edge Function "admin-users" (memakai service role), bukan langsung dari browser.
-- Jalankan setelah 05_balasan.sql. Aman dijalankan ulang.
alter table public.profiles add column if not exists active boolean not null default true;
