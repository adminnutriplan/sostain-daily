-- Balasan komentar: karyawan membalas komentar Manajer, satu balasan per komentar.
-- Jalankan setelah 04_operasional.sql. Aman dijalankan ulang.

alter table public.comments
  add column if not exists reply_to uuid references public.comments(id) on delete cascade;

-- Satu komentar hanya boleh punya satu balasan
create unique index if not exists comments_one_reply on public.comments(reply_to) where reply_to is not null;

-- Karyawan hanya boleh membalas komentar miliknya sendiri (hari yang sama, bukan balasan dari balasan)
drop policy if exists comments_reply on public.comments;
create policy comments_reply on public.comments for insert to authenticated
  with check (
    reply_to is not null
    and not public.is_manager()
    and author_id = auth.uid()
    and employee_id = auth.uid()
    and exists (
      select 1 from public.comments p
      where p.id = comments.reply_to and p.employee_id = auth.uid()
        and p.reply_to is null and p.log_date = comments.log_date
    )
  );

-- Manajer tidak boleh membuat balasan, dan balasan dibatasi 500 karakter
create or replace function public.comments_reply_guard() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.reply_to is not null then
    if public.is_manager() then raise exception 'Balasan hanya untuk karyawan'; end if;
    if char_length(btrim(new.body)) > 500 then raise exception 'Balasan maksimal 500 karakter'; end if;
  end if;
  return new;
end $$;
drop trigger if exists comments_reply_guard on public.comments;
create trigger comments_reply_guard before insert on public.comments
  for each row execute function public.comments_reply_guard();

-- Balasan tidak dikirim sebagai push ke karyawan (push hanya untuk komentar dari Manajer).
create or replace function public.notify_comment_push() returns trigger
language plpgsql security definer set search_path = public, extensions as $$
declare u text; s text;
begin
  if new.reply_to is not null then return new; end if;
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
