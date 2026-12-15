-- Manajer juga mengisi Hasil Kerja sendiri (migrasi 09), jadi manajer juga boleh mengunggah foto hasil kerjanya.
-- Sebelumnya photos_insert menolak semua manajer ("new row violates row-level security policy").
-- Aturan lain tetap: hanya ke folder milik sendiri, hanya untuk tanggal hari ini (WIB).

drop policy if exists photos_insert on storage.objects;
create policy photos_insert on storage.objects for insert to authenticated
  with check (bucket_id = 'result-photos'
              and (storage.foldername(name))[1] = auth.uid()::text
              and (storage.foldername(name))[2] = to_char(public.wib_now(), 'YYYY-MM-DD'));
