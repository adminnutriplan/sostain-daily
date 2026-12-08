-- Memo: pengumuman dengan masa tayang 24 jam, 3 hari, atau 7 hari (maks 7 hari), 1 sematan, cabut, perpanjang.
-- Jalankan setelah 02_pengumuman_love.sql dan 07_manajer_isi.sql.

alter table public.announcements add column if not exists pinned boolean not null default false;

-- Semua manajer boleh mencabut dan mengubah (sematan, perpanjangan) memo mana pun
drop policy if exists ann_update on public.announcements;
create policy ann_update on public.announcements for update to authenticated
  using (public.is_manager()) with check (public.is_manager());
drop policy if exists ann_delete on public.announcements;
create policy ann_delete on public.announcements for delete to authenticated
  using (public.is_manager());

-- Penjaga: masa tayang maksimal 7 hari dari sekarang; isi memo tidak bisa diubah (cabut lalu terbitkan ulang)
create or replace function public.ann_guard() returns trigger
language plpgsql set search_path = public as $$
begin
  if new.expires_at > now() + interval '7 days 5 minutes' then
    raise exception 'Masa tayang memo maksimal 7 hari';
  end if;
  if tg_op = 'UPDATE' and (new.body is distinct from old.body or new.author_id is distinct from old.author_id
                           or new.created_at is distinct from old.created_at) then
    raise exception 'Isi memo tidak bisa diubah. Cabut lalu terbitkan memo baru';
  end if;
  return new;
end $$;
drop trigger if exists ann_guard_t on public.announcements;
create trigger ann_guard_t before insert or update on public.announcements
  for each row execute function public.ann_guard();

-- Maksimal 1 sematan: menyematkan memo melepas sematan lainnya
create or replace function public.ann_one_pin() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  update public.announcements set pinned = false where id <> new.id and pinned;
  return null;
end $$;
drop trigger if exists ann_one_pin_t on public.announcements;
create trigger ann_one_pin_t after insert or update of pinned on public.announcements
  for each row when (new.pinned) execute function public.ann_one_pin();
