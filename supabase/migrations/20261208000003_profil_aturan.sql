-- Tambahan: profil (nama, ikon, email kontak) dan aturan rencana minimal 2 pekerjaan.
-- Jalankan setelah 02_pengumuman_love.sql. Aman dijalankan ulang.

alter table public.profiles add column if not exists avatar smallint check (avatar between 0 and 11);

-- Email kontak dipisah dari profiles supaya tidak terbaca semua karyawan
create table if not exists public.profile_contacts (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  email text not null check (char_length(email) <= 200)
);
alter table public.profile_contacts enable row level security;
drop policy if exists contacts_read on public.profile_contacts;
create policy contacts_read on public.profile_contacts for select to authenticated
  using (user_id = auth.uid() or public.is_manager());

-- Satu-satunya jalan mengubah profil: role/username/urutan tidak bisa disentuh pengguna
create or replace function public.update_profile(p_name text, p_avatar int, p_email text)
returns void language plpgsql security definer set search_path = public as $$
declare n text := btrim(coalesce(p_name, '')); e text := btrim(coalesce(p_email, ''));
begin
  if auth.uid() is null then raise exception 'Belum login'; end if;
  if char_length(n) < 2 or char_length(n) > 60 then raise exception 'Nama harus 2 sampai 60 karakter'; end if;
  if p_avatar is not null and (p_avatar < 0 or p_avatar > 11) then raise exception 'Ikon tidak valid'; end if;
  update public.profiles set full_name = n, avatar = p_avatar where id = auth.uid();
  if e = '' then
    delete from public.profile_contacts where user_id = auth.uid();
  else
    if e !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then raise exception 'Format email tidak valid'; end if;
    insert into public.profile_contacts(user_id, email) values (auth.uid(), e)
      on conflict (user_id) do update set email = excluded.email;
  end if;
end $$;
revoke all on function public.update_profile(text, int, text) from public, anon;
grant execute on function public.update_profile(text, int, text) to authenticated;

-- Aturan baru: rencana minimal 2 pekerjaan (pekerjaan ke-3 opsional)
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
    if new.plan_items is null or jsonb_array_length(new.plan_items) < 2 then
      raise exception 'Rencana minimal 2 pekerjaan';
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
