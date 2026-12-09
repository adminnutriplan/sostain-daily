-- Hak akses untuk service_role (dipakai scripts/seed-users.mjs dan ketiga Edge Function).
-- 20261208000011_grants.sql hanya memberi hak ke authenticated. Jika proyek dibuat dengan opsi
-- "Grant API access to new tables automatically" mati, service_role tidak punya hak tabel dan
-- pembuatan akun, push, serta kelola akun gagal dengan "permission denied". Aman bila hak sudah ada.
grant usage on schema public to service_role;
grant all on all tables in schema public to service_role;
grant all on all sequences in schema public to service_role;
grant execute on all functions in schema public to service_role;
alter default privileges in schema public grant all on tables to service_role;
alter default privileges in schema public grant all on sequences to service_role;
alter default privileges in schema public grant execute on functions to service_role;
