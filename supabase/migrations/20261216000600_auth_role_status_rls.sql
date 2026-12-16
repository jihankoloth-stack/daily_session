begin;

-- Add account status to existing profiles table (active / inactive)
alter table public.profiles
  add column if not exists status text not null default 'active'
  check (status in ('active', 'inactive'));

create index if not exists profiles_role_status_idx
  on public.profiles (role, status);

-- Only active users whose authenticated email matches their profile record
-- receive an effective role in RLS policies and RPCs.
create or replace function public.daily_session_current_role()
returns text
language sql
stable
security invoker
set search_path = ''
as $$
  select role
  from public.profiles
  where id = (select auth.uid())
    and status = 'active'
    and (
      nullif(btrim(coalesce((select auth.jwt() ->> 'email'), '')), '') is null
      or lower(btrim(coalesce(email, ''))) = lower(btrim((select auth.jwt() ->> 'email')))
    )
$$;

-- Only active Admin or Advisor accounts can update their own profile details.
drop policy if exists profiles_update_own on public.profiles;
create policy profiles_update_own on public.profiles
  for update to authenticated
  using (
    (select auth.uid()) = id
    and public.daily_session_current_role() in ('admin', 'advisor')
  )
  with check (
    (select auth.uid()) = id
    and public.daily_session_current_role() in ('admin', 'advisor')
  );

-- Restrict daily_session_records to active Admin or Advisor owners.
drop policy if exists daily_session_records_own on public.daily_session_records;
create policy daily_session_records_own on public.daily_session_records
  for all to authenticated
  using (
    (select auth.uid()) = owner_id
    and public.daily_session_current_role() in ('admin', 'advisor')
  )
  with check (
    (select auth.uid()) = owner_id
    and public.daily_session_current_role() in ('admin', 'advisor')
  );

create or replace function public.apply_daily_session_changes(changes jsonb)
returns void
language plpgsql
security invoker
set search_path = ''
as $$
declare
  account uuid := auth.uid();
  change jsonb;
  record_kind text;
  record_key text;
  operation text;
  body jsonb;
begin
  if account is null or public.daily_session_current_role() not in ('admin', 'advisor') then
    raise exception 'Authorized Admin or Advisor account required' using errcode = '42501';
  end if;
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

-- Block inactive accounts from reading or updating notifications.
drop policy if exists morning_notifications_read on public.morning_notifications;
create policy morning_notifications_read on public.morning_notifications
  for select to authenticated
  using (
    recipient_id = (select auth.uid())
    and public.daily_session_current_role() is not null
  );

drop policy if exists morning_notifications_mark_read on public.morning_notifications;
create policy morning_notifications_mark_read on public.morning_notifications
  for update to authenticated
  using (
    recipient_id = (select auth.uid())
    and public.daily_session_current_role() is not null
  )
  with check (
    recipient_id = (select auth.uid())
    and public.daily_session_current_role() is not null
  );

-- Ensure profile relationship reads only expose active related profiles.
create or replace function public.morning_can_read_profile(target uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select case public.daily_session_current_role()
    when 'admin' then exists(
      select 1 from public.profiles
      where id = target and role in ('advisor', 'user')
    )
    when 'advisor' then exists(
      select 1 from public.morning_advisor_interns a
      join public.profiles p on p.id = a.intern_id and p.role = 'user' and p.status = 'active'
      where a.advisor_id = (select auth.uid()) and a.intern_id = target
    )
    when 'user' then exists(
      select 1 from public.morning_advisor_interns a
      join public.profiles p on p.id = a.advisor_id and p.role = 'advisor' and p.status = 'active'
      where a.intern_id = (select auth.uid()) and a.advisor_id = target
    )
    else false end
$$;

-- Ensure morning_command enforces active status on actors and targets.
create or replace function public.morning_command(action text, args jsonb)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  actor uuid := auth.uid();
  actor_role text := public.daily_session_current_role();
  advisor uuid;
  intern uuid;
  group_key uuid;
  session_key uuid;
  assignment_key uuid;
  date_value date;
  category_value public.morning_category;
  content_value text;
  display_group text;
begin
  if actor is null or actor_role is null then
    raise exception 'Active authorized account required' using errcode = '42501';
  end if;
  if action in ('assign_interns','remove_intern','reassign_intern','schedule','cancel') then
    if actor_role is distinct from 'admin' then
      raise exception 'Admin access required' using errcode = '42501';
    end if;
    if action = 'cancel' then
      update public.morning_sessions set status = 'cancelled'
        where id = (args->>'session_id')::uuid and status = 'scheduled'
          and session_date >= (now() at time zone 'Asia/Kolkata')::date;
      if not found then raise exception 'This session cannot be cancelled'; end if;
      return;
    end if;
    advisor := (args->>'advisor_id')::uuid;
    if not exists(
      select 1 from public.profiles
      where id = advisor and role = 'advisor' and status = 'active'
    ) then
      raise exception 'Choose an active advisor';
    end if;
    if action = 'schedule' then
      date_value := (args->>'date')::date;
      if date_value < (now() at time zone 'Asia/Kolkata')::date then
        raise exception 'Choose today or a future date';
      end if;
      insert into public.morning_sessions(advisor_id,session_date) values(advisor,date_value) returning id into session_key;
      insert into public.morning_notifications(recipient_id,session_id,event_key,title,message)
        values(advisor,session_key,'assigned:'||session_key,'Morning Session Assigned',
          'You have been assigned to conduct the interns'' morning session on '||to_char(date_value,'FMDD Month YYYY')||'.');
    elsif action = 'remove_intern' then
      delete from public.morning_advisor_interns where advisor_id = advisor and intern_id = (args->>'intern_id')::uuid;
    elsif action = 'reassign_intern' then
      intern := (args->>'intern_id')::uuid;
      if not exists(select 1 from public.profiles where id = intern and role = 'user' and status = 'active') then
        raise exception 'Choose an active intern';
      end if;
      insert into public.morning_advisor_interns(advisor_id,intern_id) values(advisor,intern) on conflict do nothing;
      delete from public.morning_advisor_interns where advisor_id = (args->>'previous_advisor_id')::uuid
        and advisor_id <> advisor and intern_id = intern;
    else
      for intern in select value::uuid from jsonb_array_elements_text(args->'intern_ids') loop
        if not exists(select 1 from public.profiles where id = intern and role = 'user' and status = 'active') then
          raise exception 'Choose active interns';
        end if;
        insert into public.morning_advisor_interns(advisor_id,intern_id) values(advisor,intern) on conflict do nothing;
      end loop;
    end if;
    return;
  end if;

  if actor_role is distinct from 'advisor' then
    raise exception 'Advisor access required' using errcode = '42501';
  end if;
  group_key := (args->>'group_id')::uuid;
  if action = 'save_group' then
    if group_key is null then
      insert into public.morning_groups(advisor_id,code,name) values(actor,btrim(args->>'code'),btrim(args->>'name'));
    else
      update public.morning_groups set code=btrim(args->>'code'),name=btrim(args->>'name')
        where id=group_key and advisor_id=actor;
      if not found then raise exception 'Group not found'; end if;
    end if;
    return;
  elsif action = 'delete_group' then
    delete from public.morning_groups where id=group_key and advisor_id=actor;
    return;
  end if;
  if group_key is not null then
    select code || ' · ' || name into display_group from public.morning_groups where id=group_key and advisor_id=actor;
    if not found then raise exception 'Choose one of your groups'; end if;
  end if;
  if action in ('set_group','assign_topic') then
    intern := (args->>'intern_id')::uuid;
    perform 1 from public.morning_advisor_interns a join public.profiles p on p.id=a.intern_id
      where a.advisor_id=actor and a.intern_id=intern and p.role='user' and p.status='active' for key share of a;
    if not found then raise exception 'Choose one of your assigned interns'; end if;
  end if;
  if action = 'set_group' then
    if group_key is null then
      delete from public.morning_memberships where advisor_id=actor and intern_id=intern;
    else
      insert into public.morning_memberships(advisor_id,intern_id,group_id) values(actor,intern,group_key)
        on conflict(advisor_id,intern_id) do update set group_id=excluded.group_id;
    end if;
    return;
  end if;
  category_value := (args->>'category')::public.morning_category;
  content_value := btrim(args->>'content');
  if action = 'assign_topic' then
    insert into public.morning_topics(advisor_id,intern_id,category,content) values(actor,intern,category_value,content_value);
  elsif action = 'publish_group' then
    session_key := (args->>'session_id')::uuid;
    select session_date into date_value from public.morning_sessions where id=session_key and advisor_id=actor
      and status='scheduled' and session_date >= (now() at time zone 'Asia/Kolkata')::date for update;
    if not found then raise exception 'Choose one of your upcoming scheduled sessions'; end if;
    insert into public.morning_group_sessions(session_id,advisor_id,group_id,group_name,category,content)
      values(session_key,actor,group_key,display_group,category_value,content_value) returning id into assignment_key;
    insert into public.morning_participants(assignment_id,intern_id)
      select assignment_key,m.intern_id from public.morning_memberships m join public.profiles p on p.id=m.intern_id
      where m.group_id=group_key and p.role='user' and p.status='active';
    if not found then raise exception 'Add interns to the group first'; end if;
    insert into public.morning_notifications(recipient_id,session_id,assignment_id,event_key,title,message)
      select intern_id,session_key,assignment_key,'group:'||assignment_key,'Morning Session Assignment',
        'Your group '||display_group||' has been assigned to the morning session on '||
        to_char(date_value,'FMDD Month YYYY')||'. Category: '||replace(category_value::text,'_',' ')||'.'
      from public.morning_participants where assignment_id=assignment_key;
  else raise exception 'Unknown action';
  end if;
end $$;

create or replace function public.morning_queue_reminders(run_at timestamptz default now())
returns void
language sql
security definer
set search_path = ''
as $$
  insert into public.morning_notifications(recipient_id,session_id,event_key,title,message)
  select s.advisor_id,s.id,'reminder:'||s.id,'Morning Session Reminder',
    'Reminder: You are assigned to conduct tomorrow''s interns'' morning session.'
  from public.morning_sessions s
  join public.profiles p on p.id=s.advisor_id and p.role='advisor' and p.status='active'
  where s.status='scheduled' and s.session_date=(run_at at time zone 'Asia/Kolkata')::date + 1
  on conflict(recipient_id,event_key) do nothing
$$;

create or replace function public.morning_register_push_device(installation uuid, device_platform text, device_token text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null or public.daily_session_current_role() is null then
    raise exception 'Active authorized account required' using errcode = '42501';
  end if;
  if device_token is null then
    delete from public.morning_push_devices where installation_id=installation and recipient_id=auth.uid();
    return;
  end if;
  insert into public.morning_push_devices(recipient_id,installation_id,platform,token)
    values(auth.uid(),installation,device_platform,device_token)
    on conflict(installation_id) do update set token=excluded.token,platform=excluded.platform,updated_at=now()
    where public.morning_push_devices.recipient_id=auth.uid();
  if not found then raise exception 'Installation belongs to another account' using errcode = '42501'; end if;
end $$;

revoke all on function
  public.daily_session_current_role(),
  public.apply_daily_session_changes(jsonb),
  public.morning_can_read_profile(uuid),
  public.morning_command(text, jsonb),
  public.morning_queue_reminders(timestamptz),
  public.morning_register_push_device(uuid, text, text)
from public, anon, authenticated;

grant execute on function
  public.daily_session_current_role(),
  public.apply_daily_session_changes(jsonb),
  public.morning_can_read_profile(uuid),
  public.morning_command(text, jsonb),
  public.morning_register_push_device(uuid, text, text)
to authenticated;

commit;
