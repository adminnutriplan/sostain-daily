-- Foto pada catatan Hasil Kerja (maks 1 per catatan, dikompres di HP). Jalankan setelah 02b.
-- Referensi foto disimpan di dalam daily_logs.result_marks / result_extras (kunci "photo"), jadi tidak ada kolom baru.

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('result-photos', 'result-photos', false, 1048576, array['image/jpeg'])
on conflict (id) do update set public = false, file_size_limit = 1048576, allowed_mime_types = array['image/jpeg'];

-- Path: <employee_id>/<yyyy-mm-dd WIB hari ini>/<id>.jpg
drop policy if exists photos_read   on storage.objects;
drop policy if exists photos_insert on storage.objects;
drop policy if exists photos_delete on storage.objects;

create policy photos_read on storage.objects for select to authenticated
  using (bucket_id = 'result-photos'
         and ((storage.foldername(name))[1] = auth.uid()::text or public.is_manager()));

create policy photos_insert on storage.objects for insert to authenticated
  with check (bucket_id = 'result-photos'
              and (storage.foldername(name))[1] = auth.uid()::text
              and (storage.foldername(name))[2] = to_char(public.wib_now(), 'YYYY-MM-DD')
              and not public.is_manager());

create policy photos_delete on storage.objects for delete to authenticated
  using (bucket_id = 'result-photos' and (storage.foldername(name))[1] = auth.uid()::text);

-- Daftar file yang sudah lewat 7 hari (dipanggil Edge Function purge-photos dengan service role)
create or replace function public.stale_photo_paths() returns setof text
language sql security definer set search_path = public, storage as $$
  select name from storage.objects
  where bucket_id = 'result-photos' and created_at < now() - interval '8 days'
  limit 500
$$;
revoke all on function public.stale_photo_paths() from public, anon, authenticated;
grant execute on function public.stale_photo_paths() to service_role;
