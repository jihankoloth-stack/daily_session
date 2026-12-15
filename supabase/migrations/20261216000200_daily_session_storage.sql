begin;

-- Existing Daily Session documents are independent of the project's workspace tables.
create table public.daily_session_records (
  owner_id uuid not null references auth.users(id) on delete cascade,
  kind text not null check (kind in ('students', 'sessions', 'activities', 'assignments', 'completion_records')),
  record_id text not null check (length(record_id) between 1 and 300),
  payload jsonb not null check (
    jsonb_typeof(payload) = 'object' and
    (payload ->> 'userId') is not distinct from owner_id::text
  ),
  primary key (owner_id, kind, record_id)
);
create unique index daily_session_student_name
  on public.daily_session_records (owner_id, (payload ->> 'nameLower'))
  where kind = 'students';

alter table public.daily_session_records enable row level security;
revoke all on public.daily_session_records from public, anon, authenticated;
grant select, insert, update, delete on public.daily_session_records to authenticated;
create policy daily_session_records_own on public.daily_session_records
  for all to authenticated using ((select auth.uid()) = owner_id)
  with check ((select auth.uid()) = owner_id);

create function public.apply_daily_session_changes(changes jsonb)
returns void language plpgsql security invoker set search_path = '' as $$
declare
  account uuid := auth.uid();
  change jsonb;
  record_kind text;
  record_key text;
  operation text;
  body jsonb;
begin
  if account is null then raise exception 'Authentication required' using errcode = '42501'; end if;
  for change in select value from jsonb_array_elements(changes) loop
    record_kind := change ->> 'kind';
    record_key := change ->> 'id';
    operation := change ->> 'action';
    body := change -> 'payload';
    if operation = 'delete' then
      delete from public.daily_session_records
      where owner_id = account and kind = record_kind and record_id = record_key;
    elsif operation = 'update' then
      update public.daily_session_records r set payload = r.payload || body
      where owner_id = account and kind = record_kind and record_id = record_key;
      if not found then raise exception 'Record does not exist'; end if;
    elsif operation in ('set', 'merge') then
      insert into public.daily_session_records as r (owner_id, kind, record_id, payload)
      values (account, record_kind, record_key, body || jsonb_build_object('userId', account))
      on conflict (owner_id, kind, record_id) do update
      set payload = case when operation = 'merge' then r.payload || excluded.payload else excluded.payload end;
    else
      raise exception 'Unsupported record operation' using errcode = '22023';
    end if;
  end loop;
end;
$$;
revoke all on function public.apply_daily_session_changes(jsonb) from public, anon, authenticated;
grant execute on function public.apply_daily_session_changes(jsonb) to authenticated;

-- Publish only change notifications to private, owner-scoped channels.
create policy daily_session_receive_changes on realtime.messages
  for select to authenticated using (
    (select realtime.topic()) like ('daily-session:' || (select auth.uid())::text || ':%')
  );

create function public.daily_session_publish_change()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  perform realtime.send('{}'::jsonb, 'changed',
    'daily-session:' || coalesce(new.owner_id, old.owner_id)::text ||
    ':' || coalesce(new.kind, old.kind), true);
  return null;
end;
$$;
revoke all on function public.daily_session_publish_change() from public, anon, authenticated;
create trigger daily_session_records_changed after insert or update or delete
  on public.daily_session_records for each row
  execute function public.daily_session_publish_change();

insert into storage.buckets (id, name, public)
values ('daily-session-photos', 'daily-session-photos', false);
create policy daily_session_photos_own on storage.objects for all to authenticated
  using (bucket_id = 'daily-session-photos' and (storage.foldername(name))[1] = (select auth.uid())::text)
  with check (bucket_id = 'daily-session-photos' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy daily_session_photos_boundary on storage.objects as restrictive for all to public
  using (bucket_id <> 'daily-session-photos' or (storage.foldername(name))[1] = (select auth.uid())::text)
  with check (bucket_id <> 'daily-session-photos' or (storage.foldername(name))[1] = (select auth.uid())::text);

commit;
