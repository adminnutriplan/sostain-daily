-- Sostain Daily — skema Supabase. Jalankan di SQL Editor (sekali).
create extension if not exists pg_net;
create extension if not exists pg_cron;

-- ========== Tabel ==========
create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  username text unique not null,
  full_name text not null,
  role text not null check (role in ('manager','employee')),
  position text,
  ord int not null
);

create table public.daily_logs (
  employee_id uuid not null references public.profiles(id) on delete cascade,
  log_date date not null,
  plan_items jsonb,
  plan_at timestamptz,
  result_marks jsonb,
  result_extras jsonb,
  result_at timestamptz,
  primary key (employee_id, log_date)
);

create table public.comments (
  id uuid primary key default gen_random_uuid(),
  employee_id uuid not null references public.profiles(id) on delete cascade,
  log_date date not null,
  author_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  body text not null check (char_length(btrim(body)) between 1 and 1000),
  created_at timestamptz not null default now(),
  read_at timestamptz
);
create index on public.comments (employee_id, log_date);

create table public.push_subscriptions (
  endpoint text primary key,
  user_id uuid not null references public.profiles(id) on delete cascade,
  p256dh text not null,
  auth text not null,
  created_at timestamptz not null default now()
);
create index on public.push_subscriptions (user_id);

-- Konfigurasi webhook push (tidak bisa dibaca klien)
create table public.app_config (key text primary key, value text not null);
alter table public.app_config enable row level security;  -- tanpa policy = tertutup

-- ========== Fungsi bantu ==========
create or replace function public.is_manager() returns boolean
language sql stable security definer set search_path = public as
$$ select exists(select 1 from public.profiles where id = auth.uid() and role = 'manager') $$;

create or replace function public.wib_now() returns timestamp
language sql stable as $$ select now() at time zone 'Asia/Jakarta' $$;

-- ========== Aturan jam 12 WIB & stempel waktu ==========
create or replace function public.daily_logs_guard() returns trigger
language plpgsql security definer set search_path = public as $$
declare w timestamp := public.wib_now();
begin
  if auth.uid() is not null and new.employee_id <> auth.uid() then
    raise exception 'Tidak diizinkan';
  end if;
  if new.log_date <> w::date then
    raise exception 'Hanya bisa mengisi untuk hari ini';
  end if;
  if tg_op = 'INSERT' or new.plan_items is distinct from old.plan_items then
    if w::time >= time '12:00' then
      raise exception 'Waktu pengisian rencana sudah ditutup (setelah 12:00 WIB)';
    end if;
    if new.plan_items is null or jsonb_array_length(new.plan_items) < 3 then
      raise exception 'Rencana minimal 3 pekerjaan';
    end if;
    new.plan_at := now();
  end if;
  if (tg_op = 'INSERT' and new.result_marks is not null)
     or (tg_op = 'UPDATE' and new.result_marks is distinct from old.result_marks) then
    if new.plan_items is null then
      raise exception 'Isi rencana kerja dulu';
    end if;
    new.result_at := now();
  end if;
  return new;
end $$;
create trigger daily_logs_guard before insert or update on public.daily_logs
  for each row execute function public.daily_logs_guard();

-- ========== RLS ==========
alter table public.profiles enable row level security;
alter table public.daily_logs enable row level security;
alter table public.comments enable row level security;
alter table public.push_subscriptions enable row level security;

create policy profiles_read on public.profiles for select to authenticated using (true);

create policy logs_read on public.daily_logs for select to authenticated
  using (employee_id = auth.uid() or public.is_manager());
create policy logs_insert on public.daily_logs for insert to authenticated
  with check (employee_id = auth.uid() and not public.is_manager());
create policy logs_update on public.daily_logs for update to authenticated
  using (employee_id = auth.uid()) with check (employee_id = auth.uid());

create policy comments_read on public.comments for select to authenticated
  using (employee_id = auth.uid() or public.is_manager());
create policy comments_insert on public.comments for insert to authenticated
  with check (public.is_manager() and author_id = auth.uid());
-- push_subscriptions: tanpa policy; akses hanya lewat RPC di bawah

-- ========== RPC ==========
create or replace function public.register_push(p_endpoint text, p_p256dh text, p_auth text)
returns void language sql security definer set search_path = public as $$
  insert into public.push_subscriptions(endpoint, user_id, p256dh, auth)
  values (p_endpoint, auth.uid(), p_p256dh, p_auth)
  on conflict (endpoint) do update
    set user_id = excluded.user_id, p256dh = excluded.p256dh, auth = excluded.auth;
$$;

create or replace function public.unregister_push(p_endpoint text)
returns void language sql security definer set search_path = public as $$
  delete from public.push_subscriptions where endpoint = p_endpoint and user_id = auth.uid();
$$;

create or replace function public.mark_comment_read(p_id uuid)
returns void language sql security definer set search_path = public as $$
  update public.comments set read_at = coalesce(read_at, now())
  where id = p_id and employee_id = auth.uid();
$$;

revoke all on function public.register_push, public.unregister_push, public.mark_comment_read from public, anon;
grant execute on function public.register_push, public.unregister_push, public.mark_comment_read to authenticated;

-- ========== Realtime ==========
alter publication supabase_realtime add table public.comments, public.daily_logs;

-- ========== Hapus data > 7 hari (setiap hari 17:30 UTC = 00:30 WIB) ==========
select cron.schedule('sostain-purge', '30 17 * * *', $$
  delete from public.comments  where log_date < (now() at time zone 'Asia/Jakarta')::date - 6;
  delete from public.daily_logs where log_date < (now() at time zone 'Asia/Jakarta')::date - 6;
$$);
