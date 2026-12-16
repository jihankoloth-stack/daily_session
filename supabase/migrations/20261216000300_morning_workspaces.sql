begin;

-- The older workspace tables use external IDs. These tables reference Auth profiles.
create table public.morning_advisor_interns (
  advisor_id uuid references public.profiles(id) on delete cascade,
  intern_id uuid references public.profiles(id) on delete cascade,
  assigned_at timestamptz not null default now(),
  primary key (advisor_id, intern_id),
  check (advisor_id <> intern_id)
);
create index on public.morning_advisor_interns(intern_id);
create table public.morning_sessions (
  id uuid primary key default gen_random_uuid(),
  advisor_id uuid not null references public.profiles(id),
  session_date date not null,
  status text not null default 'scheduled' check(status in ('scheduled','cancelled')),
  created_at timestamptz not null default now(),
  unique(id, advisor_id)
);
create unique index morning_one_advisor_per_date on public.morning_sessions(session_date)
  where status = 'scheduled';
create table public.morning_groups (
  id uuid primary key default gen_random_uuid(),
  advisor_id uuid not null references public.profiles(id),
  code text not null check (length(btrim(code)) between 1 and 40),
  name text not null check (length(btrim(name)) between 1 and 120),
  unique(id, advisor_id)
);
create unique index morning_group_code on public.morning_groups(advisor_id, lower(btrim(code)));
create unique index morning_group_name on public.morning_groups(advisor_id, lower(btrim(name)));
create table public.morning_memberships (
  advisor_id uuid not null,
  intern_id uuid not null,
  group_id uuid not null,
  primary key(advisor_id, intern_id),
  foreign key(advisor_id, intern_id) references public.morning_advisor_interns on delete cascade,
  foreign key(group_id, advisor_id) references public.morning_groups(id, advisor_id) on delete cascade
);
create type public.morning_category as enum ('national_news','international_news','word_of_the_day','topic','quote');
create table public.morning_topics (
  id uuid primary key default gen_random_uuid(),
  advisor_id uuid not null references public.profiles(id),
  intern_id uuid not null references public.profiles(id),
  category public.morning_category not null,
  content text not null check (length(btrim(content)) between 1 and 4000),
  created_at timestamptz not null default now()
);
create table public.morning_group_sessions (
  id uuid primary key default gen_random_uuid(),
  session_id uuid not null,
  advisor_id uuid not null,
  group_id uuid not null,
  group_name text not null,
  category public.morning_category not null,
  content text not null check (length(btrim(content)) between 1 and 4000),
  unique(session_id,group_id),
  foreign key(session_id,advisor_id) references public.morning_sessions(id,advisor_id),
  foreign key(group_id,advisor_id) references public.morning_groups(id,advisor_id)
);
create table public.morning_participants (
  assignment_id uuid references public.morning_group_sessions(id) on delete cascade,
  intern_id uuid references public.profiles(id),
  primary key(assignment_id,intern_id)
);
create index on public.morning_participants(intern_id);
create table public.morning_notifications (
  id uuid primary key default gen_random_uuid(),
  recipient_id uuid not null references public.profiles(id) on delete cascade,
  session_id uuid not null references public.morning_sessions(id),
  assignment_id uuid references public.morning_group_sessions(id),
  event_key text not null,
  title text not null,
  message text not null,
  read_at timestamptz,
  created_at timestamptz not null default now(),
  unique(recipient_id,event_key)
);

-- The only elevated reads below return relationship booleans or display names.
create function public.morning_is_participant(target uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists(select 1 from public.morning_participants
    where assignment_id = target and intern_id = auth.uid())
$$;
create function public.morning_can_view_session(target uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists(select 1 from public.morning_group_sessions g
    join public.morning_participants p on p.assignment_id = g.id
    where g.session_id = target and p.intern_id = auth.uid())
$$;
create function public.morning_can_read_profile(target uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select case public.daily_session_current_role()
    when 'admin' then exists(select 1 from public.profiles where id = target and role in ('advisor','user'))
    when 'advisor' then exists(select 1 from public.morning_advisor_interns a
      join public.profiles p on p.id = a.intern_id and p.role = 'user'
      where a.advisor_id = auth.uid() and a.intern_id = target)
    when 'user' then exists(select 1 from public.morning_advisor_interns a
      join public.profiles p on p.id = a.advisor_id and p.role = 'advisor'
      where a.intern_id = auth.uid() and a.advisor_id = target)
    else false end
$$;
create function public.morning_group_roster(target uuid) returns table (full_name text)
language sql stable security definer set search_path = '' as $$
  select p.full_name from public.morning_memberships m
    join public.profiles p on p.id = m.intern_id and p.role = 'user'
  where m.group_id = target and public.daily_session_current_role() = 'user'
    and exists(select 1 from public.morning_memberships own
      where own.group_id = target and own.intern_id = auth.uid())
  order by p.full_name
$$;

do $$
declare t text;
begin
  foreach t in array array['morning_advisor_interns','morning_sessions','morning_groups',
    'morning_memberships','morning_topics','morning_group_sessions','morning_participants','morning_notifications']
  loop
    execute format('alter table public.%I enable row level security',t);
    execute format('revoke all on public.%I from public, anon, authenticated',t);
    execute format('grant select on public.%I to authenticated',t);
  end loop;
end $$;

create policy morning_profile_relationship on public.profiles for select to authenticated
using (public.morning_can_read_profile(id));
create policy morning_links_read on public.morning_advisor_interns for select to authenticated using (
  public.daily_session_current_role() = 'admin' or
  (public.daily_session_current_role() = 'advisor' and advisor_id = auth.uid()) or
  (public.daily_session_current_role() = 'user' and intern_id = auth.uid()));
create policy morning_sessions_read on public.morning_sessions for select to authenticated using (
  public.daily_session_current_role() = 'admin' or
  (public.daily_session_current_role() = 'advisor' and advisor_id = auth.uid()) or
  (public.daily_session_current_role() = 'user' and public.morning_can_view_session(id)));
create policy morning_memberships_read on public.morning_memberships for select to authenticated using (
  public.daily_session_current_role() = 'admin' or
  (public.daily_session_current_role() = 'advisor' and advisor_id = auth.uid()) or
  (public.daily_session_current_role() = 'user' and intern_id = auth.uid()));
create policy morning_groups_read on public.morning_groups for select to authenticated using (
  public.daily_session_current_role() = 'admin' or
  (public.daily_session_current_role() = 'advisor' and advisor_id = auth.uid()) or
  (public.daily_session_current_role() = 'user' and exists(
    select 1 from public.morning_memberships m where m.group_id = id and m.intern_id = auth.uid())));
create policy morning_topics_read on public.morning_topics for select to authenticated using (
  public.daily_session_current_role() = 'admin' or
  (public.daily_session_current_role() = 'advisor' and advisor_id = auth.uid()) or
  (public.daily_session_current_role() = 'user' and intern_id = auth.uid()));
create policy morning_group_sessions_read on public.morning_group_sessions for select to authenticated using (
  public.daily_session_current_role() = 'admin' or
  (public.daily_session_current_role() = 'advisor' and advisor_id = auth.uid()) or
  (public.daily_session_current_role() = 'user' and public.morning_is_participant(id)));
create policy morning_participants_read on public.morning_participants for select to authenticated using (
  public.daily_session_current_role() = 'admin' or
  (public.daily_session_current_role() = 'user' and intern_id = auth.uid()) or
  (public.daily_session_current_role() = 'advisor' and exists(select 1
    from public.morning_group_sessions g where g.id = assignment_id and g.advisor_id = auth.uid())));
create policy morning_notifications_read on public.morning_notifications for select to authenticated
  using (recipient_id = auth.uid());
create policy morning_notifications_mark_read on public.morning_notifications for update to authenticated
  using (recipient_id = auth.uid()) with check (recipient_id = auth.uid());
grant update(read_at) on public.morning_notifications to authenticated;

-- One audited write entry point. Every branch checks the authenticated profile role.
create function public.morning_command(action text, args jsonb) returns void
language plpgsql security definer set search_path = '' as $$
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
  if actor is null then raise exception 'Sign in required' using errcode = '42501'; end if;
  if action in ('assign_interns','remove_intern','reassign_intern','schedule','cancel') then
    if actor_role is distinct from 'admin' then raise exception 'Admin access required' using errcode = '42501'; end if;
    if action = 'cancel' then
      update public.morning_sessions set status = 'cancelled'
        where id = (args->>'session_id')::uuid and status = 'scheduled'
          and session_date >= (now() at time zone 'Asia/Kolkata')::date;
      if not found then raise exception 'This session cannot be cancelled'; end if;
      return;
    end if;
    advisor := (args->>'advisor_id')::uuid;
    if not exists(select 1 from public.profiles where id = advisor and role = 'advisor') then
      raise exception 'Choose an active advisor'; end if;
    if action = 'schedule' then
      date_value := (args->>'date')::date;
      if date_value < (now() at time zone 'Asia/Kolkata')::date then raise exception 'Choose today or a future date'; end if;
      insert into public.morning_sessions(advisor_id,session_date) values(advisor,date_value) returning id into session_key;
      insert into public.morning_notifications(recipient_id,session_id,event_key,title,message)
        values(advisor,session_key,'assigned:'||session_key,'Morning Session Assigned',
          'You have been assigned to conduct the interns'' morning session on '||to_char(date_value,'FMDD Month YYYY')||'.');
    elsif action = 'remove_intern' then
      delete from public.morning_advisor_interns where advisor_id = advisor and intern_id = (args->>'intern_id')::uuid;
    elsif action = 'reassign_intern' then
      intern := (args->>'intern_id')::uuid;
      if not exists(select 1 from public.profiles where id = intern and role = 'user') then raise exception 'Choose an active intern'; end if;
      insert into public.morning_advisor_interns(advisor_id,intern_id) values(advisor,intern) on conflict do nothing;
      delete from public.morning_advisor_interns where advisor_id = (args->>'previous_advisor_id')::uuid
        and advisor_id <> advisor and intern_id = intern;
    else
      for intern in select value::uuid from jsonb_array_elements_text(args->'intern_ids') loop
        if not exists(select 1 from public.profiles where id = intern and role = 'user') then raise exception 'Choose active interns'; end if;
        insert into public.morning_advisor_interns(advisor_id,intern_id) values(advisor,intern) on conflict do nothing;
      end loop;
    end if;
    return;
  end if;

  if actor_role is distinct from 'advisor' then raise exception 'Advisor access required' using errcode = '42501'; end if;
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
      where a.advisor_id=actor and a.intern_id=intern and p.role='user' for key share of a;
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
      where m.group_id=group_key and p.role='user';
    if not found then raise exception 'Add interns to the group first'; end if;
    insert into public.morning_notifications(recipient_id,session_id,assignment_id,event_key,title,message)
      select intern_id,session_key,assignment_key,'group:'||assignment_key,'Morning Session Assignment',
        'Your group '||display_group||' has been assigned to the morning session on '||
        to_char(date_value,'FMDD Month YYYY')||'. Category: '||replace(category_value::text,'_',' ')||'.'
      from public.morning_participants where assignment_id=assignment_key;
  else raise exception 'Unknown action';
  end if;
end $$;

create function public.morning_queue_reminders(run_at timestamptz default now()) returns void
language sql security definer set search_path = '' as $$
  insert into public.morning_notifications(recipient_id,session_id,event_key,title,message)
  select s.advisor_id,s.id,'reminder:'||s.id,'Morning Session Reminder',
    'Reminder: You are assigned to conduct tomorrow''s interns'' morning session.'
  from public.morning_sessions s join public.profiles p on p.id=s.advisor_id and p.role='advisor'
  where s.status='scheduled' and s.session_date=(run_at at time zone 'Asia/Kolkata')::date + 1
  on conflict(recipient_id,event_key) do nothing
$$;
revoke all on function public.morning_queue_reminders(timestamptz) from public,anon,authenticated;
revoke all on function public.morning_command(text,jsonb), public.morning_is_participant(uuid),
  public.morning_can_view_session(uuid), public.morning_can_read_profile(uuid),
  public.morning_group_roster(uuid) from public,anon,authenticated;
grant execute on function public.morning_command(text,jsonb), public.morning_is_participant(uuid),
  public.morning_can_view_session(uuid), public.morning_can_read_profile(uuid),
  public.morning_group_roster(uuid) to authenticated;

-- Reuse the private user-channel authorization installed in Requirement 01.
create function public.morning_broadcast_change() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  row_data jsonb := case when tg_op='DELETE' then to_jsonb(old) else to_jsonb(new) end;
  recipient text;
begin
  foreach recipient in array array[row_data->>'advisor_id', row_data->>'intern_id', row_data->>'recipient_id']
  loop
    if recipient is not null then
      perform realtime.send('{}'::jsonb, 'changed', 'daily-session:'||recipient||':morning', true);
    end if;
  end loop;
  return null;
end $$;
revoke all on function public.morning_broadcast_change() from public,anon,authenticated;
do $$
declare t text;
begin
  foreach t in array array['morning_advisor_interns','morning_sessions','morning_groups',
     'morning_memberships','morning_topics','morning_participants','morning_notifications']
  loop
    execute format('create trigger morning_broadcast after insert or update or delete on public.%I
      for each row execute function public.morning_broadcast_change()', t);
  end loop;
end $$;

commit;
