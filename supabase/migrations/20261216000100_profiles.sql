begin;

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  email text,
  full_name text,
  photo_url text,
  role text not null default 'user' check (role in ('admin', 'advisor', 'user')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.profiles enable row level security;
revoke all on public.profiles from public, anon, authenticated;
grant select on public.profiles to authenticated;
grant update (full_name, photo_url) on public.profiles to authenticated;

create policy profiles_read_own on public.profiles for select to authenticated
  using ((select auth.uid()) = id);
create policy profiles_update_own on public.profiles for update to authenticated
  using ((select auth.uid()) = id) with check ((select auth.uid()) = id);

create function public.daily_session_sync_profile()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'INSERT' then
    insert into public.profiles (id, email, full_name, role)
    values (new.id, new.email, left(new.raw_user_meta_data ->> 'full_name', 200), 'user')
    on conflict (id) do nothing;
  else
    update public.profiles set email = new.email where id = new.id;
  end if;
  return new;
end;
$$;
revoke all on function public.daily_session_sync_profile() from public, anon, authenticated;

create trigger daily_session_create_profile after insert on auth.users
  for each row execute function public.daily_session_sync_profile();
create trigger daily_session_sync_email after update of email on auth.users
  for each row when (old.email is distinct from new.email)
  execute function public.daily_session_sync_profile();

create function public.daily_session_profile_timestamp()
returns trigger language plpgsql set search_path = '' as $$
begin
  new.updated_at := now();
  return new;
end;
$$;
revoke all on function public.daily_session_profile_timestamp() from public, anon, authenticated;
create trigger daily_session_profile_timestamp before update on public.profiles
  for each row execute function public.daily_session_profile_timestamp();

insert into public.profiles (id, email, full_name, created_at)
select id, email, left(raw_user_meta_data ->> 'full_name', 200), coalesce(created_at, now())
from auth.users on conflict (id) do nothing;

-- For future policies. Executes with the caller's permissions and sees only their row.
create function public.daily_session_current_role()
returns text language sql stable security invoker set search_path = '' as $$
  select role from public.profiles where id = (select auth.uid())
$$;
revoke all on function public.daily_session_current_role() from public, anon, authenticated;
grant execute on function public.daily_session_current_role() to authenticated;

commit;
