create extension if not exists pg_net with schema extensions;

alter table public.morning_notifications
  add column if not exists kind text not null default 'assignment',
  add column if not exists deliver_after timestamptz not null default now(),
  add column if not exists cancelled_at timestamptz,
  add column if not exists activity public.morning_category,
  add column if not exists scheduled_date date;

create index if not exists idx_morning_notifications_due
  on public.morning_notifications (deliver_after)
  where cancelled_at is null;

drop policy if exists morning_notifications_read on public.morning_notifications;
create policy morning_notifications_read
  on public.morning_notifications
  for select
  to authenticated
  using (
    recipient_id = auth.uid()
    and cancelled_at is null
    and public.daily_session_current_role() is not null
  );

create table if not exists public.morning_push_devices (
  id uuid primary key default gen_random_uuid(),
  recipient_id uuid not null references public.profiles(id) on delete cascade,
  installation_id uuid not null unique,
  platform text not null check (platform in ('android', 'ios', 'web')),
  token text not null unique,
  updated_at timestamptz not null default now()
);

create index if not exists idx_morning_push_devices_recipient
  on public.morning_push_devices (recipient_id);

create table if not exists public.morning_push_deliveries (
  notification_id uuid not null references public.morning_notifications(id) on delete cascade,
  device_id uuid not null references public.morning_push_devices(id) on delete cascade,
  attempts integer not null default 0,
  available_at timestamptz not null default now(),
  delivered_at timestamptz,
  terminal boolean not null default false,
  last_error text,
  updated_at timestamptz not null default now(),
  primary key (notification_id, device_id)
);

create index if not exists idx_morning_push_deliveries_queue
  on public.morning_push_deliveries (available_at)
  where delivered_at is null and not terminal;

alter table public.morning_push_devices enable row level security;
alter table public.morning_push_deliveries enable row level security;

revoke all on public.morning_push_devices from anon, authenticated;
revoke all on public.morning_push_deliveries from anon, authenticated;
grant select, update on public.morning_push_deliveries to service_role;
grant select on public.morning_push_devices to service_role;

create or replace function public.morning_register_push_device(
  installation uuid,
  device_platform text,
  device_token text
)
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
    delete from public.morning_push_devices
    where installation_id = installation
      and recipient_id = auth.uid();
    return;
  end if;

  delete from public.morning_push_devices
  where token = device_token
    and recipient_id <> auth.uid();

  insert into public.morning_push_devices(recipient_id, installation_id, platform, token, updated_at)
  values (auth.uid(), installation, device_platform, device_token, now())
  on conflict (installation_id) do update
    set recipient_id = auth.uid(),
        token = excluded.token,
        platform = excluded.platform,
        updated_at = now();
end;
$$;

revoke all on function public.morning_register_push_device(uuid, text, text) from public;
grant execute on function public.morning_register_push_device(uuid, text, text) to authenticated;

create or replace function public.morning_enqueue_push()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.cancelled_at is not null then
    update public.morning_push_deliveries
    set terminal = true, updated_at = now()
    where notification_id = new.id
      and delivered_at is null;
    return null;
  end if;

  insert into public.morning_push_deliveries(notification_id, device_id, available_at)
  select new.id, d.id, coalesce(new.deliver_after, now())
  from public.morning_push_devices d
  where d.recipient_id = new.recipient_id
  on conflict (notification_id, device_id) do update
    set available_at = excluded.available_at,
        terminal = false,
        updated_at = now()
    where public.morning_push_deliveries.delivered_at is null;
  return null;
end;
$$;

drop trigger if exists morning_enqueue_push on public.morning_notifications;
create trigger morning_enqueue_push
  after insert or update of deliver_after, cancelled_at, message on public.morning_notifications
  for each row execute function public.morning_enqueue_push();

create or replace function public.morning_enqueue_push_for_device()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.morning_push_deliveries(notification_id, device_id, available_at)
  select n.id, new.id, greatest(coalesce(n.deliver_after, now()), now())
  from public.morning_notifications n
  join public.morning_sessions s on s.id = n.session_id
  left join public.morning_group_sessions gs on gs.id = n.assignment_id
  where n.recipient_id = new.recipient_id
    and n.cancelled_at is null
    and s.status = 'scheduled'
    and (n.assignment_id is null or gs.status = 'scheduled')
    and (
      n.deliver_after >= now() - interval '12 hours'
      or (n.scheduled_date is not null and n.scheduled_date >= (now() at time zone 'Asia/Kolkata')::date)
    )
  on conflict (notification_id, device_id) do nothing;
  return null;
end;
$$;

drop trigger if exists morning_enqueue_push_for_device on public.morning_push_devices;
create trigger morning_enqueue_push_for_device
  after insert or update of token, recipient_id on public.morning_push_devices
  for each row execute function public.morning_enqueue_push_for_device();

create or replace function public.morning_claim_push()
returns table(
  notification_id uuid,
  device_id uuid,
  attempts integer,
  platform text,
  token text,
  title text,
  message text
)
language sql
security definer
set search_path = ''
as $$
  with candidates as (
    select d.notification_id, d.device_id
    from public.morning_push_deliveries d
    join public.morning_notifications n on n.id = d.notification_id
    join public.morning_sessions s on s.id = n.session_id
    left join public.morning_group_sessions gs on gs.id = n.assignment_id
    join public.morning_push_devices p on p.id = d.device_id and p.recipient_id = n.recipient_id
    where not d.terminal
      and d.delivered_at is null
      and d.attempts < 8
      and d.available_at <= now()
      and n.cancelled_at is null
      and n.deliver_after <= now()
      and s.status = 'scheduled'
      and (n.assignment_id is null or gs.status = 'scheduled')
    order by d.available_at
    limit 30
    for update of d skip locked
  ), claimed as (
    update public.morning_push_deliveries d
      set attempts = d.attempts + 1,
          available_at = now() + interval '3 minutes',
          updated_at = now()
    from candidates c
    where d.notification_id = c.notification_id
      and d.device_id = c.device_id
    returning d.notification_id, d.device_id, d.attempts
  )
  select c.notification_id, c.device_id, c.attempts, p.platform, p.token, n.title, n.message
  from claimed c
  join public.morning_notifications n on n.id = c.notification_id
  join public.morning_push_devices p on p.id = c.device_id;
$$;

revoke all on function public.morning_claim_push() from public, authenticated;
grant execute on function public.morning_claim_push() to service_role;

create schema if not exists private;

create or replace function private.morning_activity_label(cat public.morning_category)
returns text
language sql
immutable
set search_path = ''
as $$
  select case cat
    when 'host' then 'Host'
    when 'tech_related_news' then 'Tech Related News'
    when 'national_news' then 'National News'
    when 'international_news' then 'International News'
    when 'quote' then 'Quote of the Day'
    when 'topic' then 'Topic Presentation'
    when 'word_of_the_day' then 'Word of the Day'
    when 'self_introduction' then 'Self Introduction'
    else initcap(replace(cat::text, '_', ' '))
  end;
$$;

create or replace function private.morning_sync_intern_notifications(
  p_assignment_id uuid,
  p_session_id uuid,
  p_session_date date,
  p_intern_id uuid,
  p_activity public.morning_category
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_intern_name text;
  v_first_name text;
  v_date_label text := to_char(p_session_date, 'FMMonth FMDD');
  v_act_label text := coalesce(private.morning_activity_label(p_activity), 'Morning Session Activity');
  v_prev_due timestamptz := ((p_session_date - 1)::timestamp + time '18:00') at time zone 'Asia/Kolkata';
  v_same_due timestamptz := (p_session_date::timestamp + time '07:00') at time zone 'Asia/Kolkata';
  v_existing_assign_id uuid;
  v_existing_assign_delivered boolean;
  v_assign_msg text;
  v_prev_msg text;
  v_same_msg text;
begin
  select coalesce(nullif(btrim(full_name), ''), nullif(split_part(coalesce(email, ''), '@', 1), ''), 'Intern')
  into v_intern_name
  from public.profiles
  where id = p_intern_id;

  v_first_name := coalesce(nullif(btrim(v_intern_name), ''), 'Intern');
  v_assign_msg := 'Hi ' || v_first_name || '! Your assigned activity for ' || v_date_label || ' is ' || v_act_label || '.';
  v_prev_msg := 'Hi ' || v_first_name || '! Reminder: You have been assigned ' || v_act_label || ' for tomorrow, ' || v_date_label || '. Please be prepared.';
  v_same_msg := 'Good morning ' || v_first_name || '! Your activity for today is ' || v_act_label || '. All the best!';

  select n.id,
         exists(
           select 1 from public.morning_push_deliveries d
           where d.notification_id = n.id and d.delivered_at is not null
         )
  into v_existing_assign_id, v_existing_assign_delivered
  from public.morning_notifications n
  where n.recipient_id = p_intern_id
    and n.assignment_id = p_assignment_id
    and n.kind = 'assignment'
    and n.cancelled_at is null
  order by n.created_at desc
  limit 1;

  if v_existing_assign_id is not null and not v_existing_assign_delivered then
    update public.morning_notifications
    set title = 'Activity Reminder',
        message = v_assign_msg,
        deliver_after = now(),
        activity = p_activity,
        scheduled_date = p_session_date
    where id = v_existing_assign_id
      and (message is distinct from v_assign_msg or scheduled_date is distinct from p_session_date);
  elsif v_existing_assign_id is null or exists (
    select 1 from public.morning_notifications n
    where n.id = v_existing_assign_id
      and (n.message is distinct from v_assign_msg or n.scheduled_date is distinct from p_session_date)
  ) then
    insert into public.morning_notifications(
      recipient_id, session_id, assignment_id, event_key, title, message, kind, deliver_after, activity, scheduled_date
    ) values (
      p_intern_id,
      p_session_id,
      p_assignment_id,
      'group:' || p_assignment_id || ':' || p_intern_id || ':' || coalesce(p_activity::text, 'none') || ':' || p_session_date::text || ':' || extract(epoch from clock_timestamp())::bigint::text,
      'Activity Reminder',
      v_assign_msg,
      'assignment',
      now(),
      p_activity,
      p_session_date
    );
  end if;

  if v_prev_due > now() then
    insert into public.morning_notifications(
      recipient_id, session_id, assignment_id, event_key, title, message, kind, deliver_after, activity, scheduled_date
    ) values (
      p_intern_id,
      p_session_id,
      p_assignment_id,
      'prev_day:' || p_assignment_id || ':' || p_intern_id,
      'Activity Reminder',
      v_prev_msg,
      'prev_day_reminder',
      v_prev_due,
      p_activity,
      p_session_date
    )
    on conflict (recipient_id, event_key) do update
      set title = excluded.title,
          message = excluded.message,
          deliver_after = excluded.deliver_after,
          activity = excluded.activity,
          scheduled_date = excluded.scheduled_date,
          cancelled_at = null
      where not exists (
        select 1 from public.morning_push_deliveries d
        where d.notification_id = public.morning_notifications.id
          and d.delivered_at is not null
      );
  else
    update public.morning_notifications
    set cancelled_at = now()
    where recipient_id = p_intern_id
      and event_key = 'prev_day:' || p_assignment_id || ':' || p_intern_id
      and cancelled_at is null
      and not exists (
        select 1 from public.morning_push_deliveries d
        where d.notification_id = public.morning_notifications.id
          and d.delivered_at is not null
      );
  end if;

  if v_same_due > now() then
    insert into public.morning_notifications(
      recipient_id, session_id, assignment_id, event_key, title, message, kind, deliver_after, activity, scheduled_date
    ) values (
      p_intern_id,
      p_session_id,
      p_assignment_id,
      'same_day:' || p_assignment_id || ':' || p_intern_id,
      'Activity Reminder',
      v_same_msg,
      'same_day_reminder',
      v_same_due,
      p_activity,
      p_session_date
    )
    on conflict (recipient_id, event_key) do update
      set title = excluded.title,
          message = excluded.message,
          deliver_after = excluded.deliver_after,
          activity = excluded.activity,
          scheduled_date = excluded.scheduled_date,
          cancelled_at = null
      where not exists (
        select 1 from public.morning_push_deliveries d
        where d.notification_id = public.morning_notifications.id
          and d.delivered_at is not null
      );
  else
    update public.morning_notifications
    set cancelled_at = now()
    where recipient_id = p_intern_id
      and event_key = 'same_day:' || p_assignment_id || ':' || p_intern_id
      and cancelled_at is null
      and not exists (
        select 1 from public.morning_push_deliveries d
        where d.notification_id = public.morning_notifications.id
          and d.delivered_at is not null
      );
  end if;
end;
$$;

create or replace function private.dispatch_morning_push()
returns bigint
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_secret text;
  v_request_id bigint;
begin
  if extract(hour from now() at time zone 'Asia/Kolkata') = 16 then
    perform public.morning_queue_reminders();
  end if;

  if not exists (
    select 1
    from public.morning_push_deliveries d
    join public.morning_notifications n on n.id = d.notification_id
    where not d.terminal
      and d.delivered_at is null
      and d.attempts < 8
      and d.available_at <= now()
      and n.cancelled_at is null
      and n.deliver_after <= now()
  ) then
    return null;
  end if;

  select decrypted_secret into v_secret
  from vault.decrypted_secrets
  where name = 'MORNING_PUSH_JOB_SECRET'
  limit 1;

  if v_secret is null or length(v_secret) = 0 then
    return null;
  end if;

  select net.http_post(
    url := 'https://jsjsdsykpgnvhnguizsl.supabase.co/functions/v1/morning-push',
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'Authorization', 'Bearer ' || v_secret
    ),
    body := '{}'::jsonb
  ) into v_request_id;

  return v_request_id;
end;
$$;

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
  participant_rec record;
  session_rec record;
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
      update public.morning_notifications
        set cancelled_at = now()
        where session_id = (args->>'session_id')::uuid and cancelled_at is null;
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
      insert into public.morning_notifications(recipient_id,session_id,event_key,title,message,kind,deliver_after,scheduled_date)
        values(advisor,session_key,'assigned:'||session_key,'Morning Session Assigned',
          'You have been assigned to conduct the interns'' morning session on '||to_char(date_value,'FMDD Month YYYY')||'.',
          'advisor_session', now(), date_value);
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
        if clean_code is null then clean_code := 'GRP'; end if;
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

    if category_value is not null then
      for session_rec in
        select gs.id as assignment_id, s.id as session_id, s.session_date
        from public.morning_group_sessions gs
        join public.morning_sessions s on s.id = gs.session_id
        where gs.group_id = group_key
          and gs.advisor_id = actor
          and gs.status = 'scheduled'
          and s.status = 'scheduled'
          and s.session_date >= (now() at time zone 'Asia/Kolkata')::date
      loop
        insert into public.morning_participants(assignment_id, intern_id, activity, notes)
        values (session_rec.assignment_id, intern, category_value, clean_notes)
        on conflict (assignment_id, intern_id) do update
          set activity = excluded.activity,
              notes = excluded.notes;

        perform private.morning_sync_intern_notifications(
          session_rec.assignment_id,
          session_rec.session_id,
          session_rec.session_date,
          intern,
          category_value
        );
      end loop;
    end if;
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

    update public.morning_notifications n
    set cancelled_at = now()
    where n.assignment_id = assignment_key
      and n.cancelled_at is null
      and not exists (
        select 1 from public.morning_memberships m
        join public.profiles pr on pr.id = m.intern_id
        where m.group_id = group_key and m.advisor_id = actor
          and m.intern_id = n.recipient_id and pr.role = 'user' and pr.status = 'active'
      );

    delete from public.morning_participants p
    where p.assignment_id = assignment_key
      and not exists (
        select 1 from public.morning_memberships m
        join public.profiles pr on pr.id = m.intern_id
        where m.group_id = group_key and m.advisor_id = actor
          and m.intern_id = p.intern_id and pr.role = 'user' and pr.status = 'active'
      );

    insert into public.morning_participants(assignment_id, intern_id, activity, notes)
    select assignment_key, m.intern_id, coalesce(m.activity, category_value), m.activity_notes
    from public.morning_memberships m
    join public.profiles p on p.id = m.intern_id
    where m.group_id = group_key and m.advisor_id = actor and p.role = 'user' and p.status = 'active'
    on conflict (assignment_id, intern_id) do update
      set activity = excluded.activity,
          notes = excluded.notes;

    for participant_rec in
      select mp.intern_id, coalesce(mp.activity, category_value) as activity
      from public.morning_participants mp
      where mp.assignment_id = assignment_key
    loop
      perform private.morning_sync_intern_notifications(
        assignment_key,
        session_key,
        date_value,
        participant_rec.intern_id,
        participant_rec.activity
      );
    end loop;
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

      if clean_code in ('completed', 'cancelled') then
        update public.morning_notifications
        set cancelled_at = now()
        where assignment_id = assignment_key
          and cancelled_at is null
          and not exists (
            select 1 from public.morning_push_deliveries d
            where d.notification_id = public.morning_notifications.id
              and d.delivered_at is not null
          );
      end if;
    end if;
    if session_key is not null then
      select scope into existing_session_scope from public.morning_sessions where id = session_key and advisor_id = actor;
      if not found then raise exception 'Session not found'; end if;
      if existing_session_scope = 'advisor' or clean_code = 'completed' then
        update public.morning_sessions set status = clean_code where id = session_key and advisor_id = actor;
        if clean_code in ('completed', 'cancelled') then
          update public.morning_notifications
          set cancelled_at = now()
          where session_id = session_key
            and cancelled_at is null
            and not exists (
              select 1 from public.morning_push_deliveries d
              where d.notification_id = public.morning_notifications.id
                and d.delivered_at is not null
            );
        end if;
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
    select session_date into date_value from public.morning_sessions where id = session_key and advisor_id = actor
      and status = 'scheduled' and session_date >= (now() at time zone 'Asia/Kolkata')::date for update;
    if not found then raise exception 'Choose one of your upcoming scheduled sessions'; end if;
    insert into public.morning_group_sessions(session_id, advisor_id, group_id, group_name, category, content, day_label)
      values (session_key, actor, group_key, display_group, category_value, content_value, clean_day) returning id into assignment_key;
    insert into public.morning_participants(assignment_id, intern_id, activity, notes)
      select assignment_key, m.intern_id, coalesce(m.activity, category_value), m.activity_notes
      from public.morning_memberships m join public.profiles p on p.id = m.intern_id
      where m.group_id = group_key and m.advisor_id = actor and p.role = 'user' and p.status = 'active';
    if not found then raise exception 'Add interns to the group first'; end if;
    for participant_rec in
      select mp.intern_id, coalesce(mp.activity, category_value) as activity
      from public.morning_participants mp
      where mp.assignment_id = assignment_key
    loop
      insert into public.morning_notifications(
        recipient_id, session_id, assignment_id, event_key, title, message, kind, deliver_after, activity, scheduled_date
      )
      select participant_rec.intern_id, session_key, assignment_key,
        'group:' || assignment_key,
        'Activity Reminder',
        'Hi ' || coalesce(nullif(btrim(p.full_name), ''), 'Intern') || '! Your assigned activity for ' ||
        to_char(date_value, 'FMMonth FMDD') || ' is ' || private.morning_activity_label(participant_rec.activity) || '.',
        'assignment', now(), participant_rec.activity, date_value
      from public.profiles p where p.id = participant_rec.intern_id;

      if ((date_value - 1)::timestamp + time '18:00') at time zone 'Asia/Kolkata' > now() then
        insert into public.morning_notifications(
          recipient_id, session_id, assignment_id, event_key, title, message, kind, deliver_after, activity, scheduled_date
        )
        select participant_rec.intern_id, session_key, assignment_key,
          'prev_day:' || assignment_key || ':' || participant_rec.intern_id,
          'Activity Reminder',
          'Hi ' || coalesce(nullif(btrim(p.full_name), ''), 'Intern') || '! Reminder: You have been assigned ' ||
          private.morning_activity_label(participant_rec.activity) || ' for tomorrow, ' ||
          to_char(date_value, 'FMMonth FMDD') || '. Please be prepared.',
          'prev_day_reminder',
          ((date_value - 1)::timestamp + time '18:00') at time zone 'Asia/Kolkata',
          participant_rec.activity, date_value
        from public.profiles p where p.id = participant_rec.intern_id
        on conflict (recipient_id, event_key) do nothing;
      end if;

      if (date_value::timestamp + time '07:00') at time zone 'Asia/Kolkata' > now() then
        insert into public.morning_notifications(
          recipient_id, session_id, assignment_id, event_key, title, message, kind, deliver_after, activity, scheduled_date
        )
        select participant_rec.intern_id, session_key, assignment_key,
          'same_day:' || assignment_key || ':' || participant_rec.intern_id,
          'Activity Reminder',
          'Good morning ' || coalesce(nullif(btrim(p.full_name), ''), 'Intern') || '! Your activity for today is ' ||
          private.morning_activity_label(participant_rec.activity) || '. All the best!',
          'same_day_reminder',
          (date_value::timestamp + time '07:00') at time zone 'Asia/Kolkata',
          participant_rec.activity, date_value
        from public.profiles p where p.id = participant_rec.intern_id
        on conflict (recipient_id, event_key) do nothing;
      end if;
    end loop;
  else
    raise exception 'Unknown action';
  end if;
end $$;

do $$
begin
  if exists (select 1 from cron.job where jobname = 'dispatch-morning-push') then
    perform cron.unschedule('dispatch-morning-push');
  end if;
  perform cron.schedule('dispatch-morning-push', '* * * * *', 'select private.dispatch_morning_push();');
end;
$$;
