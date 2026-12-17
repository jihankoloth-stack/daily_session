-- 0. Extend morning_category enum (run outside a multi-statement transaction if self-hosting)
alter type public.morning_category add value if not exists 'host';
alter type public.morning_category add value if not exists 'tech_related_news';
alter type public.morning_category add value if not exists 'self_introduction';

-- 1. Extend morning_groups with day_label and created_at
alter table public.morning_groups
  add column if not exists day_label text check (day_label is null or length(btrim(day_label)) between 1 and 80),
  add column if not exists created_at timestamptz not null default now();

-- 2. Extend morning_memberships to support multi-group flexibility + per-intern activity assignment inside a group
alter table public.morning_memberships
  drop constraint if exists morning_memberships_pkey;

alter table public.morning_memberships
  add constraint morning_memberships_pkey primary key (group_id, intern_id);

alter table public.morning_memberships
  add column if not exists activity public.morning_category,
  add column if not exists activity_notes text check (activity_notes is null or length(btrim(activity_notes)) between 1 and 1000),
  add column if not exists updated_at timestamptz not null default now();

create index if not exists morning_memberships_advisor_intern_idx
  on public.morning_memberships (advisor_id, intern_id);

create index if not exists morning_memberships_group_id_idx
  on public.morning_memberships (group_id);

-- 3. Extend morning_sessions to support advisor-assigned morning sessions and completion status
alter table public.morning_sessions
  add column if not exists scope text not null default 'admin',
  add column if not exists day_label text check (day_label is null or length(btrim(day_label)) between 1 and 80);

alter table public.morning_sessions
  drop constraint if exists morning_sessions_scope_check;

alter table public.morning_sessions
  add constraint morning_sessions_scope_check check (scope in ('admin', 'advisor'));

alter table public.morning_sessions
  drop constraint if exists morning_sessions_status_check;

alter table public.morning_sessions
  add constraint morning_sessions_status_check check (status in ('scheduled', 'completed', 'cancelled'));

drop index if exists public.morning_one_advisor_per_date;

create unique index morning_one_advisor_per_date
  on public.morning_sessions (session_date)
  where status = 'scheduled' and scope = 'admin';

create unique index if not exists morning_advisor_session_per_date
  on public.morning_sessions (advisor_id, session_date)
  where status = 'scheduled' and scope = 'advisor';

-- 4. Extend morning_group_sessions and morning_participants for per-intern activities in morning sessions
alter table public.morning_group_sessions
  add column if not exists day_label text check (day_label is null or length(btrim(day_label)) between 1 and 80),
  add column if not exists status text not null default 'scheduled',
  add column if not exists created_at timestamptz not null default now();

alter table public.morning_group_sessions
  drop constraint if exists morning_group_sessions_status_check;

alter table public.morning_group_sessions
  add constraint morning_group_sessions_status_check check (status in ('scheduled', 'completed', 'cancelled'));

create index if not exists morning_group_sessions_session_id_idx
  on public.morning_group_sessions (session_id);

create index if not exists morning_group_sessions_group_id_idx
  on public.morning_group_sessions (group_id);

alter table public.morning_participants
  add column if not exists activity public.morning_category,
  add column if not exists notes text check (notes is null or length(btrim(notes)) between 1 and 1000),
  add column if not exists status text not null default 'pending';

alter table public.morning_participants
  drop constraint if exists morning_participants_status_check;

alter table public.morning_participants
  add constraint morning_participants_status_check check (status in ('pending', 'completed'));

create index if not exists morning_topics_advisor_intern_idx
  on public.morning_topics (advisor_id, intern_id);

-- 5. Backfill & keep morning_advisor_interns synchronized with public.profiles.advisor_id
insert into public.morning_advisor_interns (advisor_id, intern_id)
select p.advisor_id, p.id
from public.profiles p
join public.profiles a on a.id = p.advisor_id and a.role = 'advisor'
where p.role = 'user'
  and p.advisor_id is not null
  and p.advisor_id <> p.id
on conflict do nothing;

create or replace function public.morning_sync_profile_advisor_link()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.role = 'user' and new.advisor_id is not null and new.advisor_id <> new.id then
    if exists (select 1 from public.profiles where id = new.advisor_id and role = 'advisor') then
      insert into public.morning_advisor_interns (advisor_id, intern_id)
      values (new.advisor_id, new.id)
      on conflict do nothing;
    end if;
    if tg_op = 'UPDATE' and old.advisor_id is distinct from new.advisor_id and old.advisor_id is not null then
      delete from public.morning_advisor_interns
      where advisor_id = old.advisor_id and intern_id = new.id;
    end if;
  elsif tg_op = 'UPDATE' and old.advisor_id is not null and new.advisor_id is null then
    delete from public.morning_advisor_interns
    where advisor_id = old.advisor_id and intern_id = new.id;
  end if;
  return new;
end;
$$;

revoke all on function public.morning_sync_profile_advisor_link() from public, anon, authenticated;

drop trigger if exists profiles_sync_advisor_link on public.profiles;
create trigger profiles_sync_advisor_link
  after insert or update of advisor_id, role on public.profiles
  for each row execute function public.morning_sync_profile_advisor_link();

-- 6. Ensure realtime broadcast fires for morning_group_sessions changes too
drop trigger if exists morning_broadcast on public.morning_group_sessions;
create trigger morning_broadcast
  after insert or update or delete on public.morning_group_sessions
  for each row execute function public.morning_broadcast_change();

-- 7. Update morning_command RPC with flexible group saving, per-intern activity assignment, and advisor morning sessions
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
  from_group_key uuid;
  session_key uuid;
  assignment_key uuid;
  date_value date;
  category_value public.morning_category;
  content_value text;
  display_group text;
  clean_name text;
  clean_code text;
  clean_day text;
  clean_notes text;
  member_item jsonb;
  member_ids uuid[] := '{}'::uuid[];
  existing_session_scope text;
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
      insert into public.morning_sessions(advisor_id,session_date,scope) values(advisor,date_value,'admin') returning id into session_key;
      insert into public.morning_notifications(recipient_id,session_id,event_key,title,message)
        values(advisor,session_key,'assigned:'||session_key,'Morning Session Assigned',
          'You have been assigned to conduct the interns'' morning session on '||to_char(date_value,'FMDD Month YYYY')||'.');
    elsif action = 'remove_intern' then
      intern := (args->>'intern_id')::uuid;
      delete from public.morning_advisor_interns where advisor_id = advisor and intern_id = intern;
      update public.profiles set advisor_id = null where id = intern and advisor_id = advisor;
    elsif action = 'reassign_intern' then
      intern := (args->>'intern_id')::uuid;
      if not exists(select 1 from public.profiles where id = intern and role = 'user' and status = 'active') then
        raise exception 'Choose an active intern';
      end if;
      insert into public.morning_advisor_interns(advisor_id,intern_id) values(advisor,intern) on conflict do nothing;
      delete from public.morning_advisor_interns where advisor_id = (args->>'previous_advisor_id')::uuid
        and advisor_id <> advisor and intern_id = intern;
      update public.profiles set advisor_id = advisor where id = intern and role = 'user';
    else
      for intern in select value::uuid from jsonb_array_elements_text(args->'intern_ids') loop
        if not exists(select 1 from public.profiles where id = intern and role = 'user' and status = 'active') then
          raise exception 'Choose active interns';
        end if;
        insert into public.morning_advisor_interns(advisor_id,intern_id) values(advisor,intern) on conflict do nothing;
        update public.profiles set advisor_id = advisor where id = intern and role = 'user';
      end loop;
    end if;
    return;
  end if;

  if actor_role is distinct from 'advisor' then
    raise exception 'Advisor access required' using errcode = '42501';
  end if;

  group_key := nullif(btrim(coalesce(args->>'group_id', '')), '')::uuid;

  if action = 'save_group' then
    clean_name := nullif(btrim(coalesce(args->>'name', '')), '');
    if clean_name is null then
      raise exception 'Group name is required' using errcode = '22023';
    end if;
    clean_code := nullif(btrim(coalesce(args->>'code', '')), '');
    clean_day := nullif(btrim(coalesce(args->>'day_label', '')), '');

    if clean_code is null then
      if group_key is not null then
        select code into clean_code from public.morning_groups where id = group_key and advisor_id = actor;
      end if;
      if clean_code is null then
        clean_code := left(nullif(regexp_replace(upper(clean_name), '[^A-Z0-9]+', '', 'g'), ''), 12);
        if clean_code is null then
          clean_code := 'GRP';
        end if;
        if exists (
          select 1 from public.morning_groups
          where advisor_id = actor and lower(btrim(code)) = lower(clean_code)
            and (group_key is null or id <> group_key)
        ) then
          clean_code := left(clean_code, 8) || '-' || upper(substring(replace(gen_random_uuid()::text, '-', ''), 1, 3));
        end if;
      end if;
    end if;

    if group_key is null then
      insert into public.morning_groups(advisor_id, code, name, day_label)
      values (actor, clean_code, clean_name, clean_day)
      returning id into group_key;
    else
      update public.morning_groups
      set code = clean_code, name = clean_name, day_label = clean_day
      where id = group_key and advisor_id = actor;
      if not found then raise exception 'Group not found'; end if;
    end if;

    if args ? 'members' and jsonb_typeof(args->'members') = 'array' then
      for member_item in select value from jsonb_array_elements(args->'members') loop
        intern := (member_item->>'intern_id')::uuid;
        if not exists (
          select 1 from public.profiles p
          where p.id = intern and p.role = 'user' and p.status = 'active'
            and (
              p.advisor_id = actor
              or exists (select 1 from public.morning_advisor_interns a where a.advisor_id = actor and a.intern_id = intern)
            )
        ) then
          raise exception 'Choose one of your assigned interns';
        end if;
        insert into public.morning_advisor_interns(advisor_id, intern_id)
        values (actor, intern) on conflict do nothing;

        category_value := nullif(btrim(coalesce(member_item->>'activity', '')), '')::public.morning_category;
        clean_notes := nullif(btrim(coalesce(member_item->>'activity_notes', '')), '');

        insert into public.morning_memberships(advisor_id, intern_id, group_id, activity, activity_notes, updated_at)
        values (actor, intern, group_key, category_value, clean_notes, now())
        on conflict (group_id, intern_id) do update
          set activity = excluded.activity,
              activity_notes = excluded.activity_notes,
              updated_at = now();

        member_ids := array_append(member_ids, intern);
      end loop;

      if coalesce((args->>'replace_members')::boolean, false) then
        delete from public.morning_memberships
        where group_id = group_key
          and advisor_id = actor
          and not (intern_id = any(member_ids));
      end if;
    elsif args ? 'intern_ids' and jsonb_typeof(args->'intern_ids') = 'array' then
      for intern in select value::uuid from jsonb_array_elements_text(args->'intern_ids') loop
        if not exists (
          select 1 from public.profiles p
          where p.id = intern and p.role = 'user' and p.status = 'active'
            and (
              p.advisor_id = actor
              or exists (select 1 from public.morning_advisor_interns a where a.advisor_id = actor and a.intern_id = intern)
            )
        ) then
          raise exception 'Choose one of your assigned interns';
        end if;
        insert into public.morning_advisor_interns(advisor_id, intern_id)
        values (actor, intern) on conflict do nothing;

        insert into public.morning_memberships(advisor_id, intern_id, group_id, updated_at)
        values (actor, intern, group_key, now())
        on conflict (group_id, intern_id) do nothing;

        member_ids := array_append(member_ids, intern);
      end loop;

      if coalesce((args->>'replace_members')::boolean, false) then
        delete from public.morning_memberships
        where group_id = group_key
          and advisor_id = actor
          and not (intern_id = any(member_ids));
      end if;
    end if;
    return;
  elsif action = 'delete_group' then
    delete from public.morning_groups where id = group_key and advisor_id = actor;
    return;
  elsif action = 'delete_topic' then
    delete from public.morning_topics
    where id = (args->>'topic_id')::uuid and advisor_id = actor;
    return;
  end if;

  if group_key is not null then
    select name, day_label into display_group, clean_day
    from public.morning_groups
    where id = group_key and advisor_id = actor;
    if not found then raise exception 'Choose one of your groups'; end if;
  end if;

  if action in ('set_group','assign_topic','set_member_activity','remove_group_member') then
    intern := (args->>'intern_id')::uuid;
    if not exists (
      select 1 from public.profiles p
      where p.id = intern and p.role = 'user' and p.status = 'active'
        and (
          p.advisor_id = actor
          or exists (select 1 from public.morning_advisor_interns a where a.advisor_id = actor and a.intern_id = intern)
        )
    ) then
      raise exception 'Choose one of your assigned interns';
    end if;
    insert into public.morning_advisor_interns(advisor_id, intern_id)
    values (actor, intern) on conflict do nothing;
  end if;

  if action = 'set_group' then
    if group_key is null then
      from_group_key := nullif(btrim(coalesce(args->>'from_group_id', '')), '')::uuid;
      if from_group_key is not null then
        delete from public.morning_memberships
        where advisor_id = actor and intern_id = intern and group_id = from_group_key;
      else
        delete from public.morning_memberships where advisor_id = actor and intern_id = intern;
      end if;
    else
      insert into public.morning_memberships(advisor_id, intern_id, group_id, updated_at)
      values (actor, intern, group_key, now())
      on conflict (group_id, intern_id) do update set updated_at = now();
    end if;
    return;
  elsif action = 'remove_group_member' then
    if group_key is null then raise exception 'Choose one of your groups'; end if;
    delete from public.morning_memberships
    where advisor_id = actor and group_id = group_key and intern_id = intern;
    return;
  elsif action = 'set_member_activity' then
    if group_key is null then raise exception 'Choose one of your groups'; end if;
    category_value := nullif(btrim(coalesce(args->>'activity', '')), '')::public.morning_category;
    clean_notes := nullif(btrim(coalesce(args->>'activity_notes', '')), '');
    insert into public.morning_memberships(advisor_id, intern_id, group_id, activity, activity_notes, updated_at)
    values (actor, intern, group_key, category_value, clean_notes, now())
    on conflict (group_id, intern_id) do update
      set activity = excluded.activity,
          activity_notes = excluded.activity_notes,
          updated_at = now();
    return;
  elsif action = 'assign_topic' then
    category_value := (args->>'category')::public.morning_category;
    content_value := btrim(args->>'content');
    insert into public.morning_topics(advisor_id, intern_id, category, content)
    values (actor, intern, category_value, content_value);
    return;
  elsif action = 'assign_group_session' then
    if group_key is null then raise exception 'Choose one of your groups'; end if;

    if args ? 'member_activities' and jsonb_typeof(args->'member_activities') = 'array' then
      for member_item in select value from jsonb_array_elements(args->'member_activities') loop
        intern := (member_item->>'intern_id')::uuid;
        if exists (select 1 from public.morning_memberships where group_id = group_key and advisor_id = actor and intern_id = intern) then
          category_value := nullif(btrim(coalesce(member_item->>'activity', '')), '')::public.morning_category;
          clean_notes := nullif(btrim(coalesce(member_item->>'notes', '')), '');
          update public.morning_memberships
          set activity = coalesce(category_value, activity),
              activity_notes = coalesce(clean_notes, activity_notes),
              updated_at = now()
          where group_id = group_key and advisor_id = actor and intern_id = intern;
        end if;
      end loop;
    end if;

    if not exists (
      select 1 from public.morning_memberships m
      join public.profiles p on p.id = m.intern_id
      where m.group_id = group_key and m.advisor_id = actor and p.role = 'user' and p.status = 'active'
    ) then
      raise exception 'Add active interns to the group first';
    end if;

    session_key := nullif(btrim(coalesce(args->>'session_id', '')), '')::uuid;
    if session_key is not null then
      select session_date into date_value
      from public.morning_sessions
      where id = session_key and advisor_id = actor and status = 'scheduled'
      for update;
      if not found then raise exception 'Choose one of your scheduled sessions'; end if;
    else
      date_value := (args->>'session_date')::date;
      if date_value is null or date_value < (now() at time zone 'Asia/Kolkata')::date then
        raise exception 'Choose today or a future date';
      end if;
      select id into session_key
      from public.morning_sessions
      where advisor_id = actor and session_date = date_value and status = 'scheduled'
      order by case when scope = 'admin' then 0 else 1 end
      limit 1;

      if session_key is null then
        insert into public.morning_sessions(advisor_id, session_date, scope, day_label)
        values (actor, date_value, 'advisor', nullif(btrim(coalesce(args->>'day_label', clean_day, '')), ''))
        returning id into session_key;
      end if;
    end if;

    select coalesce(
      nullif(btrim(coalesce(args->>'category', '')), '')::public.morning_category,
      (select m.activity from public.morning_memberships m
       where m.group_id = group_key and m.advisor_id = actor and m.activity is not null
       order by m.updated_at desc limit 1),
      'topic'::public.morning_category
    ) into category_value;

    content_value := coalesce(
      nullif(btrim(coalesce(args->>'content', '')), ''),
      'Morning session activities for ' || display_group
    );

    insert into public.morning_group_sessions(session_id, advisor_id, group_id, group_name, category, content, day_label, status)
    values (
      session_key,
      actor,
      group_key,
      display_group,
      category_value,
      content_value,
      nullif(btrim(coalesce(args->>'day_label', clean_day, '')), ''),
      'scheduled'
    )
    on conflict (session_id, group_id) do update
      set group_name = excluded.group_name,
          category = excluded.category,
          content = excluded.content,
          day_label = excluded.day_label,
          status = 'scheduled'
    returning id into assignment_key;

    delete from public.morning_participants p
    where p.assignment_id = assignment_key
      and not exists (
        select 1 from public.morning_memberships m
        join public.profiles pr on pr.id = m.intern_id
        where m.group_id = group_key and m.advisor_id = actor
          and m.intern_id = p.intern_id and pr.role = 'user' and pr.status = 'active'
      );

    insert into public.morning_participants(assignment_id, intern_id, activity, notes)
    select assignment_key, m.intern_id, m.activity, m.activity_notes
    from public.morning_memberships m
    join public.profiles p on p.id = m.intern_id
    where m.group_id = group_key and m.advisor_id = actor and p.role = 'user' and p.status = 'active'
    on conflict (assignment_id, intern_id) do update
      set activity = excluded.activity,
          notes = excluded.notes;

    insert into public.morning_notifications(recipient_id, session_id, assignment_id, event_key, title, message)
    select mp.intern_id, session_key, assignment_key, 'group:' || assignment_key, 'Morning Session Assignment',
      'Your group ' || display_group || ' has been scheduled for the morning session on ' ||
      to_char(date_value, 'FMDD Month YYYY') ||
      case when mp.activity is not null then '. Your activity: ' || initcap(replace(mp.activity::text, '_', ' ')) || '.' else '.' end
    from public.morning_participants mp
    where mp.assignment_id = assignment_key
    on conflict (recipient_id, event_key) do nothing;
    return;
  elsif action = 'update_session_status' then
    assignment_key := nullif(btrim(coalesce(args->>'assignment_id', '')), '')::uuid;
    session_key := nullif(btrim(coalesce(args->>'session_id', '')), '')::uuid;
    clean_code := args->>'status';
    if clean_code not in ('scheduled', 'completed', 'cancelled') then
      raise exception 'Invalid status' using errcode = '22023';
    end if;
    if assignment_key is not null then
      update public.morning_group_sessions
      set status = clean_code
      where id = assignment_key and advisor_id = actor;
      if not found then raise exception 'Session assignment not found'; end if;
    end if;
    if session_key is not null then
      select scope into existing_session_scope from public.morning_sessions where id = session_key and advisor_id = actor;
      if not found then raise exception 'Session not found'; end if;
      if existing_session_scope = 'advisor' or clean_code = 'completed' then
        update public.morning_sessions set status = clean_code where id = session_key and advisor_id = actor;
      end if;
    end if;
    return;
  elsif action = 'update_participant_status' then
    assignment_key := (args->>'assignment_id')::uuid;
    intern := (args->>'intern_id')::uuid;
    clean_code := args->>'status';
    if clean_code not in ('pending', 'completed') then
      raise exception 'Invalid status' using errcode = '22023';
    end if;
    update public.morning_participants mp
    set status = clean_code
    from public.morning_group_sessions gs
    where mp.assignment_id = assignment_key
      and mp.intern_id = intern
      and gs.id = mp.assignment_id
      and gs.advisor_id = actor;
    if not found then raise exception 'Participant assignment not found'; end if;
    return;
  end if;

  category_value := (args->>'category')::public.morning_category;
  content_value := btrim(args->>'content');
  if action = 'publish_group' then
    session_key := (args->>'session_id')::uuid;
    select session_date into date_value from public.morning_sessions where id=session_key and advisor_id=actor
      and status='scheduled' and session_date >= (now() at time zone 'Asia/Kolkata')::date for update;
    if not found then raise exception 'Choose one of your upcoming scheduled sessions'; end if;
    insert into public.morning_group_sessions(session_id,advisor_id,group_id,group_name,category,content,day_label)
      values(session_key,actor,group_key,display_group,category_value,content_value,clean_day) returning id into assignment_key;
    insert into public.morning_participants(assignment_id,intern_id,activity,notes)
      select assignment_key,m.intern_id,coalesce(m.activity,category_value),m.activity_notes
      from public.morning_memberships m join public.profiles p on p.id=m.intern_id
      where m.group_id=group_key and m.advisor_id=actor and p.role='user' and p.status='active';
    if not found then raise exception 'Add interns to the group first'; end if;
    insert into public.morning_notifications(recipient_id,session_id,assignment_id,event_key,title,message)
      select intern_id,session_key,assignment_key,'group:'||assignment_key,'Morning Session Assignment',
        'Your group '||display_group||' has been assigned to the morning session on '||
        to_char(date_value,'FMDD Month YYYY')||'. Category: '||replace(coalesce(activity,category_value)::text,'_',' ')||'.'
      from public.morning_participants where assignment_id=assignment_key;
  else
    raise exception 'Unknown action';
  end if;
end $$;

revoke all on function public.morning_command(text, jsonb) from public, anon, authenticated;
grant execute on function public.morning_command(text, jsonb) to authenticated;
