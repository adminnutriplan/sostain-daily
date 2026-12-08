-- Jalankan SEKALI per proyek di SQL Editor SETELAH Edge Function send-push di-deploy.
-- Jangan simpan nilai asli di Git. WEBHOOK_SECRET harus sama dengan secret di Edge Function.
insert into public.app_config(key, value) values
  ('push_url',    'https://YOUR-PROJECT-REF.supabase.co/functions/v1/send-push'),
  ('push_secret', 'GANTI-DENGAN-STRING-ACAK-PANJANG')
on conflict (key) do update set value = excluded.value;
