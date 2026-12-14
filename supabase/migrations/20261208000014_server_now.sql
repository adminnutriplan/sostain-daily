-- Waktu server untuk cap jam pada foto kamera (agar tidak bergantung pada jam HP)
create or replace function public.server_now() returns timestamptz
language sql stable security invoker set search_path = public as $$ select now() $$;
revoke all on function public.server_now() from public;
grant execute on function public.server_now() to authenticated;
