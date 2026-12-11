-- Kabar tim: leaves menampung cuti, sakit, WFH, dinas, dan terlambat.
-- Cuti dan sakit membebaskan dari kewajiban mengisi (logika aplikasi). WFH, dinas, terlambat hanya kabar.
-- Alasan dan jam tiba hanya terlihat oleh manajer (RLS lv_read). Rincian dihapus setelah 7 hari,
-- hanya jenis kabarnya (tanpa alasan) yang tersimpan permanen di daily_summary.kabar untuk CSV.

alter table public.leaves add column if not exists arrive_at text;
alter table public.leaves add column if not exists reason text;
alter table public.leaves add column if not exists note text;
alter table public.leaves drop constraint if exists leaves_kind_check;
alter table public.leaves add constraint leaves_kind_check check (kind in ('cuti','sakit','wfh','dinas','terlambat'));
alter table public.leaves drop constraint if exists leaves_arrive_check;
alter table public.leaves add constraint leaves_arrive_check check (arrive_at is null or arrive_at ~ '^([01][0-9]|2[0-3]):[0-5][0-9]$');
alter table public.leaves drop constraint if exists leaves_reason_check;
alter table public.leaves add constraint leaves_reason_check check (reason is null or reason in ('macet','urusan_lain','lainnya'));
alter table public.leaves drop constraint if exists leaves_note_check;
alter table public.leaves add constraint leaves_note_check check (note is null or char_length(note) <= 80);

-- Terlambat hanya boleh untuk hari ini (karyawan); jenis lain sampai 30 hari ke depan seperti sebelumnya
drop policy if exists lv_insert on public.leaves;
create policy lv_insert on public.leaves for insert to authenticated
  with check (
    (employee_id = auth.uid() and not public.is_manager()
      and day between public.wib_now()::date and public.wib_now()::date + 30
      and (kind <> 'terlambat' or day = public.wib_now()::date))
    or public.is_manager());
drop policy if exists lv_update on public.leaves;
create policy lv_update on public.leaves for update to authenticated
  using (employee_id = auth.uid() and day >= public.wib_now()::date)
  with check (employee_id = auth.uid() and day between public.wib_now()::date and public.wib_now()::date + 30
      and (kind <> 'terlambat' or day = public.wib_now()::date));

-- Rekap permanen: hanya jenis kabar (tanpa alasan) per orang per hari, untuk kolom "Kabar" di CSV
alter table public.daily_summary add column if not exists kabar text;
alter table public.daily_summary drop constraint if exists daily_summary_kabar_check;
alter table public.daily_summary add constraint daily_summary_kabar_check check (kabar is null or kabar in ('cuti','sakit','wfh','dinas'));

create or replace function public.leaves_summary_sync() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'DELETE' then
    -- hanya pembatalan hari ini atau ke depan yang menghapus jejak; pembersihan data lama tidak
    if old.day >= public.wib_now()::date and old.kind <> 'terlambat' then
      update public.daily_summary set kabar = null where employee_id = old.employee_id and log_date = old.day and kabar = old.kind;
      delete from public.daily_summary where employee_id = old.employee_id and log_date = old.day
        and kabar is null and plan_at is null and result_at is null and plan_count = 0 and extras_count = 0;
    end if;
    return old;
  end if;
  if new.kind = 'terlambat' then
    update public.daily_summary set kabar = null where employee_id = new.employee_id and log_date = new.day;
    delete from public.daily_summary where employee_id = new.employee_id and log_date = new.day
      and kabar is null and plan_at is null and result_at is null and plan_count = 0 and extras_count = 0;
  else
    insert into public.daily_summary(employee_id, log_date, kabar) values (new.employee_id, new.day, new.kind)
    on conflict (employee_id, log_date) do update set kabar = excluded.kabar;
  end if;
  return new;
end $$;
drop trigger if exists leaves_summary_sync_t on public.leaves;
create trigger leaves_summary_sync_t after insert or update or delete on public.leaves
  for each row execute function public.leaves_summary_sync();

-- Isi untuk cuti/sakit yang sudah tercatat
insert into public.daily_summary(employee_id, log_date, kabar)
select employee_id, day, kind from public.leaves where kind in ('cuti','sakit')
on conflict (employee_id, log_date) do update set kabar = excluded.kabar;

-- Pembersihan: rincian WFH, dinas, dan terlambat dihapus setelah 7 hari (cuti/sakit tetap 60 hari)
select cron.schedule('sostain-purge-misc', '35 17 * * *', $$
  delete from public.daily_seen where day < (now() at time zone 'Asia/Jakarta')::date - 6;
  delete from public.leaves where kind in ('wfh','dinas','terlambat') and day < (now() at time zone 'Asia/Jakarta')::date - 7;
  delete from public.leaves where day < (now() at time zone 'Asia/Jakarta')::date - 60;
$$);
