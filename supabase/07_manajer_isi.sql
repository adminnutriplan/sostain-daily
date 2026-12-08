-- Manajer juga mengisi rencana dan hasil kerja sendiri, dan bisa dipantau/dikomentari Manajer lain.
-- Jalankan setelah 06_akun.sql. Aman dijalankan ulang.

-- 1) Manajer boleh membuat catatan harian untuk dirinya sendiri (aturan jam 12:00 dan minimal 2 pekerjaan tetap berlaku lewat trigger)
drop policy if exists logs_insert on public.daily_logs;
create policy logs_insert on public.daily_logs for insert to authenticated
  with check (employee_id = auth.uid());

-- 2) Love: Manajer boleh memberi love ke karyawan atau Manajer lain, tidak ke diri sendiri
drop policy if exists loves_insert on public.loves;
create policy loves_insert on public.loves for insert to authenticated
  with check (public.is_manager() and manager_id = auth.uid() and employee_id <> auth.uid());
