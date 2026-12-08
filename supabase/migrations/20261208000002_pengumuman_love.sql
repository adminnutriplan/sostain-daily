-- Tambahan: Pengumuman (broadcast 24 jam) dan Love dari Manajer.
-- Jalankan setelah 01_schema.sql.

create table public.announcements (
  id uuid primary key default gen_random_uuid(),
  author_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  body text not null check (char_length(btrim(body)) between 1 and 1000),
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default (now() + interval '24 hours')
);
alter table public.announcements enable row level security;
-- Semua pengguna login hanya melihat yang belum kedaluwarsa
create policy ann_read on public.announcements for select to authenticated using (expires_at > now());
create policy ann_insert on public.announcements for insert to authenticated
  with check (public.is_manager() and author_id = auth.uid());

-- Love: satu Manajer maksimal satu love per karyawan per hari (jadi total maks = jumlah Manajer)
create table public.loves (
  employee_id uuid not null references public.profiles(id) on delete cascade,
  log_date date not null,
  manager_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (employee_id, log_date, manager_id)
);
alter table public.loves enable row level security;
create policy loves_read on public.loves for select to authenticated
  using (employee_id = auth.uid() or public.is_manager());
create policy loves_insert on public.loves for insert to authenticated
  with check (public.is_manager() and manager_id = auth.uid());
create policy loves_delete on public.loves for delete to authenticated
  using (public.is_manager() and manager_id = auth.uid());

alter publication supabase_realtime add table public.announcements, public.loves;

-- Perbarui jadwal pembersihan (nama sama = menimpa jadwal lama)
select cron.schedule('sostain-purge', '30 17 * * *', $$
  delete from public.comments   where log_date < (now() at time zone 'Asia/Jakarta')::date - 6;
  delete from public.loves      where log_date < (now() at time zone 'Asia/Jakarta')::date - 6;
  delete from public.daily_logs where log_date < (now() at time zone 'Asia/Jakarta')::date - 6;
  delete from public.announcements where expires_at < now();
$$);
