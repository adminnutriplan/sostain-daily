-- Modul operasional: pengaturan tim, penanda "sekali sehari" lintas perangkat,
-- hari libur, cuti/sakit, dan rekap harian permanen untuk ekspor CSV.
-- Jalankan setelah 03_push_webhook.sql. Aman dijalankan ulang.

-- ========== 1. Pengaturan tim (hanya Manajer yang boleh mengubah) ==========
create table if not exists public.team_settings (
  key text primary key,
  value text not null,
  updated_at timestamptz not null default now()
);
alter table public.team_settings enable row level security;
drop policy if exists ts_read on public.team_settings;
create policy ts_read on public.team_settings for select to authenticated using (true);

insert into public.team_settings(key, value) values
  ('roast_enabled', '1'),   -- sindiran "kosong 3 hari": 1 = aktif, 0 = mati
  ('quiz_mode', 'mwf')      -- kuis: daily = tiap hari, mwf = Senin/Rabu/Jumat, off = mati
on conflict (key) do nothing;

create or replace function public.set_team_setting(p_key text, p_value text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.is_manager() then raise exception 'Hanya Manajer'; end if;
  if p_key = 'roast_enabled' and p_value in ('0','1') then null;
  elsif p_key = 'quiz_mode' and p_value in ('daily','mwf','off') then null;
  else raise exception 'Pengaturan tidak dikenal'; end if;
  insert into public.team_settings(key, value) values (p_key, p_value)
  on conflict (key) do update set value = excluded.value, updated_at = now();
end $$;
revoke all on function public.set_team_setting(text, text) from public;
grant execute on function public.set_team_setting(text, text) to authenticated;

-- ========== 2. Penanda popup "sekali sehari" (berlaku lintas perangkat) ==========
create table if not exists public.daily_seen (
  user_id uuid not null references public.profiles(id) on delete cascade,
  kind text not null check (kind in ('quiz','streak','roast')),
  day date not null,
  primary key (user_id, kind, day)
);
alter table public.daily_seen enable row level security;  -- tanpa policy: hanya lewat fungsi di bawah

-- true = pertama kali hari ini (tampilkan popup), false = sudah pernah
create or replace function public.seen_today(p_kind text)
returns boolean language plpgsql security definer set search_path = public as $$
declare n int;
begin
  if auth.uid() is null then return false; end if;
  insert into public.daily_seen(user_id, kind, day)
  values (auth.uid(), p_kind, public.wib_now()::date)
  on conflict do nothing;
  get diagnostics n = row_count;
  return n = 1;
end $$;
revoke all on function public.seen_today(text) from public;
grant execute on function public.seen_today(text) to authenticated;

-- ========== 3. Hari libur nasional / cuti bersama ==========
create table if not exists public.holidays (
  day date primary key,
  name text not null check (char_length(btrim(name)) between 1 and 80)
);
alter table public.holidays enable row level security;
drop policy if exists hol_read on public.holidays;
create policy hol_read on public.holidays for select to authenticated using (true);

create or replace function public.add_holiday(p_day date, p_name text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.is_manager() then raise exception 'Hanya Manajer'; end if;
  insert into public.holidays(day, name) values (p_day, btrim(p_name))
  on conflict (day) do update set name = excluded.name;
end $$;
create or replace function public.remove_holiday(p_day date)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.is_manager() then raise exception 'Hanya Manajer'; end if;
  delete from public.holidays where day = p_day;
end $$;
revoke all on function public.add_holiday(date, text), public.remove_holiday(date) from public;
grant execute on function public.add_holiday(date, text), public.remove_holiday(date) to authenticated;

-- ========== 4. Cuti dan sakit per karyawan ==========
-- Karyawan hanya bisa mencatat untuk hari ini dan ke depan (maks 30 hari), tidak bisa mundur.
create table if not exists public.leaves (
  employee_id uuid not null references public.profiles(id) on delete cascade,
  day date not null,
  kind text not null check (kind in ('cuti','sakit')),
  created_at timestamptz not null default now(),
  primary key (employee_id, day)
);
alter table public.leaves enable row level security;
drop policy if exists lv_read on public.leaves;
drop policy if exists lv_insert on public.leaves;
drop policy if exists lv_update on public.leaves;
drop policy if exists lv_delete on public.leaves;
create policy lv_read on public.leaves for select to authenticated
  using (employee_id = auth.uid() or public.is_manager());
create policy lv_insert on public.leaves for insert to authenticated
  with check (
    (employee_id = auth.uid() and not public.is_manager()
      and day between public.wib_now()::date and public.wib_now()::date + 30)
    or public.is_manager());
create policy lv_update on public.leaves for update to authenticated
  using (employee_id = auth.uid() and day >= public.wib_now()::date)
  with check (employee_id = auth.uid() and day between public.wib_now()::date and public.wib_now()::date + 30);
create policy lv_delete on public.leaves for delete to authenticated
  using ((employee_id = auth.uid() and day >= public.wib_now()::date) or public.is_manager());

-- ========== 5. Rekap harian permanen (tidak ikut dihapus setelah 7 hari) ==========
-- Hanya angka ringkas, tanpa isi catatan/foto, supaya sangat kecil (~100 byte per baris).
create table if not exists public.daily_summary (
  employee_id uuid not null references public.profiles(id) on delete cascade,
  log_date date not null,
  plan_count int not null default 0,
  done_count int not null default 0,
  skip_count int not null default 0,
  extras_count int not null default 0,
  photo_count int not null default 0,
  plan_at timestamptz,
  result_at timestamptz,
  primary key (employee_id, log_date)
);
alter table public.daily_summary enable row level security;
drop policy if exists ds_read on public.daily_summary;
create policy ds_read on public.daily_summary for select to authenticated
  using (public.is_manager());

create or replace function public.daily_summary_sync() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  pc int := coalesce(jsonb_array_length(new.plan_items), 0);
  dc int := 0; sc int := 0; ec int := 0; phc int := 0;
begin
  if new.result_marks is not null then
    select count(*) filter (where v->>'s' = 'done'),
           count(*) filter (where v->>'s' = 'skip'),
           count(*) filter (where v ? 'photo' and coalesce(v->>'photo','') <> '')
      into dc, sc, phc
      from jsonb_each(new.result_marks) as t(k, v);
  end if;
  if new.result_extras is not null then
    ec := jsonb_array_length(new.result_extras);
    phc := phc + (select count(*) from jsonb_array_elements(new.result_extras) e
                  where e ? 'photo' and coalesce(e->>'photo','') <> '');
  end if;
  insert into public.daily_summary(employee_id, log_date, plan_count, done_count, skip_count, extras_count, photo_count, plan_at, result_at)
  values (new.employee_id, new.log_date, pc, dc, sc, ec, phc, new.plan_at, new.result_at)
  on conflict (employee_id, log_date) do update set
    plan_count = excluded.plan_count, done_count = excluded.done_count, skip_count = excluded.skip_count,
    extras_count = excluded.extras_count, photo_count = excluded.photo_count,
    plan_at = excluded.plan_at, result_at = excluded.result_at;
  return new;
end $$;
drop trigger if exists daily_summary_sync on public.daily_logs;
create trigger daily_summary_sync after insert or update on public.daily_logs
  for each row execute function public.daily_summary_sync();

-- Isi rekap dari data 7 hari yang sedang ada
insert into public.daily_summary(employee_id, log_date, plan_count, done_count, skip_count, extras_count, photo_count, plan_at, result_at)
select l.employee_id, l.log_date,
  coalesce(jsonb_array_length(l.plan_items), 0),
  coalesce((select count(*) from jsonb_each(l.result_marks) t(k, v) where v->>'s' = 'done'), 0),
  coalesce((select count(*) from jsonb_each(l.result_marks) t(k, v) where v->>'s' = 'skip'), 0),
  coalesce(jsonb_array_length(l.result_extras), 0),
  coalesce((select count(*) from jsonb_each(l.result_marks) t(k, v) where v ? 'photo' and coalesce(v->>'photo','') <> ''), 0)
   + coalesce((select count(*) from jsonb_array_elements(l.result_extras) e where e ? 'photo' and coalesce(e->>'photo','') <> ''), 0),
  l.plan_at, l.result_at
from public.daily_logs l
on conflict (employee_id, log_date) do nothing;

-- ========== 6. Pembersihan: tambahkan penanda harian dan cuti lama ==========
select cron.schedule('sostain-purge-misc', '35 17 * * *', $$
  delete from public.daily_seen where day < (now() at time zone 'Asia/Jakarta')::date - 6;
  delete from public.leaves     where day < (now() at time zone 'Asia/Jakarta')::date - 60;
$$);
