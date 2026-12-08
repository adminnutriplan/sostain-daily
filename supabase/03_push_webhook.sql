-- Jalankan SETELAH Edge Function "send-push" di-deploy.
-- Ganti dua nilai di bawah ini. WEBHOOK_SECRET harus sama dengan secret di Edge Function.
insert into public.app_config(key, value) values
  ('push_url',    'https://YOUR-PROJECT-REF.supabase.co/functions/v1/send-push'),
  ('push_secret', 'GANTI-DENGAN-STRING-ACAK-PANJANG')
on conflict (key) do update set value = excluded.value;

create or replace function public.notify_comment_push() returns trigger
language plpgsql security definer set search_path = public, extensions as $$
declare u text; s text;
begin
  select value into u from public.app_config where key = 'push_url';
  select value into s from public.app_config where key = 'push_secret';
  if u is null or s is null or u like '%YOUR-PROJECT-REF%' then return new; end if;
  perform net.http_post(
    url := u,
    headers := jsonb_build_object('Content-Type','application/json','x-webhook-secret', s),
    body := jsonb_build_object('comment_id', new.id)
  );
  return new;
end $$;

drop trigger if exists comments_push on public.comments;
create trigger comments_push after insert on public.comments
  for each row execute function public.notify_comment_push();

-- Push untuk pengumuman (dikirim ke semua perangkat karyawan)
create or replace function public.notify_announcement_push() returns trigger
language plpgsql security definer set search_path = public, extensions as $$
declare u text; s text;
begin
  select value into u from public.app_config where key = 'push_url';
  select value into s from public.app_config where key = 'push_secret';
  if u is null or s is null or u like '%YOUR-PROJECT-REF%' then return new; end if;
  perform net.http_post(
    url := u,
    headers := jsonb_build_object('Content-Type','application/json','x-webhook-secret', s),
    body := jsonb_build_object('announcement_id', new.id)
  );
  return new;
end $$;

drop trigger if exists announcements_push on public.announcements;
create trigger announcements_push after insert on public.announcements
  for each row execute function public.notify_announcement_push();

-- Pembersihan foto > 7 hari: setiap hari 17:45 UTC (00:45 WIB). Memanggil Edge Function purge-photos.
select cron.schedule('sostain-purge-photos', '45 17 * * *', $$
  select net.http_post(
    url := replace((select value from public.app_config where key = 'push_url'), 'send-push', 'purge-photos'),
    headers := jsonb_build_object('Content-Type','application/json',
                                  'x-webhook-secret', (select value from public.app_config where key = 'push_secret')),
    body := '{}'::jsonb
  )
$$);
