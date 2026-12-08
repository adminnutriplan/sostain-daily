-- Hak akses API untuk role login. Diperlukan karena proyek baru bisa dibuat dengan opsi
-- "Grant API access to new tables automatically" mati. Keamanan data tetap dijaga RLS + policy di atas.
grant usage on schema public to authenticated;
grant select, insert, update, delete on all tables in schema public to authenticated;
grant usage, select on all sequences in schema public to authenticated;
-- tabel internal: tidak boleh disentuh langsung dari aplikasi
revoke all on public.app_config from authenticated;
revoke all on public.daily_seen from authenticated;
-- migrasi berikutnya yang membuat tabel baru otomatis ikut mendapat hak yang sama
alter default privileges in schema public grant select, insert, update, delete on tables to authenticated;
alter default privileges in schema public grant usage, select on sequences to authenticated;
