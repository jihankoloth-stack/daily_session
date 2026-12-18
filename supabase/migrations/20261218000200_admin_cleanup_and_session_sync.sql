begin;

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
  replacement_intern uuid;
  group_key uuid;
  from_group_key uuid;
  session_key uuid;
  assignment_key uuid;
  replacement_key uuid;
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
  rep_rec record;
  v_source_group_id uuid;
  v_rep_group_id uuid;
begin
  if actor is null or actor_role is null then
    raise exception 'Active authorized account required' using errcode = '42501';
  end if;

  if action in (
    'assign_interns',
    'remove_intern',
    'reassign_intern',
    'schedule',
    'cancel',
    'clear_admin_morning_sessions'
  ) then
    if actor_role is distinct from 'admin' then
      raise exception 'Admin access required' using errcode = '42501';
    end if;

    if action = 'clear_admin_morning_sessions' then
      -- Clear only the Admin Home scheduled Morning Session list without
      -- deleting groups, evening session topics, historical completed rows,
      -- or shared advisor group assignment records.
      update public.morning_notifications n
      set cancelled_at = now()
      from public.morning_sessions s
      where n.session_id = s.id
        and s.status = 'scheduled'
        and n.cancelled_at is null
        and not exists (
          select 1 from public.morning_push_deliveries d
          where d.notification_id = n.id
            and d.delivered_at is not null
        );

      update public.morning_sessions
      set status = 'cancelled'
      where status = 'scheduled';

      delete from public.morning_sessions s
      where s.scope = 'admin'
        and s.status = 'cancelled'
        and not exists (
          select 1 from public.morning_group_sessions gs
          where gs.session_id = s.id
        )
        and not exists (
          select 1 from public.morning_notifications n
          where n.session_id = s.id
        )
        and not exists (
          select 1 from public.morning_activity_replacements r
          where r.session_id = s.id
        );
      return;
    end if;

    if action = 'cancel' then
      update public.morning_sessions set status = 'cancelled'
        where id = (args->>'session_id')::uuid and status = 'scheduled'
          and session_date >= (now() at time zone 'Asia/Kolkata')::date;
      if not found then raise exception 'This session cannot be cancelled'; end if;
      update public.morning_activity_replacements
        set status = 'cancelled', updated_by = actor, updated_at = now()
        where session_id = (args->>'session_id')::uuid and status = 'active';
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
      set code = clean_code, name = clean_name, day_label = coalesce(clean_day, day_label)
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

    date_value := nullif(btrim(coalesce(args->>'session_date', '')), '')::date;
    if date_value is not null then
      if date_value < (now() at time zone 'Asia/Kolkata')::date
         and not exists (
           select 1 from public.morning_group_sessions gs
           join public.morning_sessions s on s.id = gs.session_id
           where gs.group_id = group_key and gs.advisor_id = actor
             and gs.status = 'scheduled' and s.session_date = date_value
         ) then
        raise exception 'Choose today or a future date';
      end if;

      select id into session_key
      from public.morning_sessions
      where advisor_id = actor and session_date = date_value and status = 'scheduled'
      order by case when scope = 'admin' then 0 else 1 end
      limit 1;

      if session_key is null then
        insert into public.morning_sessions(advisor_id, session_date, scope, day_label)
        values (actor, date_value, 'advisor', clean_day)
        returning id into session_key;
      end if;

      update public.morning_notifications n
      set cancelled_at = now()
      from public.morning_group_sessions gs
      where n.assignment_id = gs.id
        and gs.group_id = group_key
        and gs.advisor_id = actor
        and gs.status = 'scheduled'
        and gs.session_id <> session_key
        and n.cancelled_at is null
        and not exists (
          select 1 from public.morning_push_deliveries d
          where d.notification_id = n.id and d.delivered_at is not null
        );

      update public.morning_activity_replacements r
      set status = 'cancelled', updated_by = actor, updated_at = now()
      from public.morning_group_sessions gs
      where r.assignment_id = gs.id
        and gs.group_id = group_key
        and gs.advisor_id = actor
        and gs.status = 'scheduled'
        and gs.session_id <> session_key
        and r.status = 'active';

      update public.morning_group_sessions
      set status = 'cancelled'
      where group_id = group_key
        and advisor_id = actor
        and status = 'scheduled'
        and session_id <> session_key;

      select coalesce(
        (select m.activity from public.morning_memberships m
         where m.group_id = group_key and m.advisor_id = actor and m.activity is not null
         order by m.updated_at desc limit 1),
        'topic'::public.morning_category
      ) into category_value;

      insert into public.morning_group_sessions(
        session_id, advisor_id, group_id, group_name, category, content, day_label, scheduled_time, status
      )
      values (
        session_key,
        actor,
        group_key,
        clean_name,
        category_value,
        'Morning session activities for ' || clean_name,
        clean_day,
        time '09:00',
        'scheduled'
      )
      on conflict (session_id, group_id) do update
        set group_name = excluded.group_name,
            category = excluded.category,
            content = excluded.content,
            scheduled_time = time '09:00',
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
        )
        and not exists (
          select 1 from public.morning_activity_replacements r
          where r.assignment_id = assignment_key
            and r.replacement_intern_id = n.recipient_id
            and r.status = 'active'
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
        if not exists (
          select 1 from public.morning_intern_leaves l
          where l.advisor_id = actor
            and l.session_date = date_value
            and l.intern_id = participant_rec.intern_id
            and l.status = 'absent'
        ) then
          perform private.morning_sync_intern_notifications(
            assignment_key,
            session_key,
            date_value,
            participant_rec.intern_id,
            participant_rec.activity
          );
        end if;
      end loop;
    end if;
    return;
  elsif action = 'delete_group' then
    update public.morning_notifications n
    set cancelled_at = now(), assignment_id = null
    from public.morning_group_sessions gs
    where n.assignment_id = gs.id
      and gs.group_id = group_key
      and gs.advisor_id = actor;

    delete from public.morning_activity_replacements
    where (source_group_id = group_key or assignment_id in (
      select id from public.morning_group_sessions where group_id = group_key and advisor_id = actor
    )) and advisor_id = actor;

    delete from public.morning_group_sessions
    where group_id = group_key and advisor_id = actor;

    delete from public.morning_groups
    where id = group_key and advisor_id = actor;
    return;
  elsif action = 'delete_group_session' then
    assignment_key := (args->>'assignment_id')::uuid;
    select gs.session_id, s.scope
    into session_key, existing_session_scope
    from public.morning_group_sessions gs
    join public.morning_sessions s on s.id = gs.session_id
    where gs.id = assignment_key and gs.advisor_id = actor;
    if not found then
      raise exception 'Session assignment not found';
    end if;

    update public.morning_notifications
    set cancelled_at = now(), assignment_id = null
    where assignment_id = assignment_key;

    delete from public.morning_activity_replacements
    where assignment_id = assignment_key and advisor_id = actor;

    delete from public.morning_group_sessions
    where id = assignment_key and advisor_id = actor;

    if existing_session_scope = 'advisor' and not exists (
      select 1 from public.morning_group_sessions gs
      where gs.session_id = session_key
    ) then
      update public.morning_notifications
      set cancelled_at = now()
      where session_id = session_key and cancelled_at is null;

      if exists (
        select 1 from public.morning_notifications n where n.session_id = session_key
      ) then
        update public.morning_sessions
        set status = 'cancelled'
        where id = session_key and advisor_id = actor and scope = 'advisor';
      else
        delete from public.morning_sessions
        where id = session_key and advisor_id = actor and scope = 'advisor';
      end if;
    end if;
    return;
  elsif action = 'delete_participant_assignment' then
    assignment_key := (args->>'assignment_id')::uuid;
    intern := (args->>'intern_id')::uuid;

    if not exists (
      select 1 from public.morning_group_sessions gs
      where gs.id = assignment_key and gs.advisor_id = actor
    ) then
      raise exception 'Session assignment not found';
    end if;

    delete from public.morning_participants mp
    where mp.assignment_id = assignment_key and mp.intern_id = intern;
    if not found then
      raise exception 'Participant assignment not found';
    end if;

    update public.morning_notifications
    set cancelled_at = now()
    where assignment_id = assignment_key
      and recipient_id = intern
      and cancelled_at is null;

    update public.morning_activity_replacements
    set status = 'cancelled', updated_by = actor, updated_at = now()
    where assignment_id = assignment_key
      and advisor_id = actor
      and status = 'active'
      and (original_intern_id = intern or replacement_intern_id = intern);
    return;
  elsif action = 'delete_topic' then
    delete from public.morning_topics
    where id = (args->>'topic_id')::uuid and advisor_id = actor;
    return;
  elsif action = 'mark_intern_leave' then
    assignment_key := (args->>'assignment_id')::uuid;
    intern := (args->>'intern_id')::uuid;
    clean_code := args->>'status';
    clean_notes := nullif(btrim(coalesce(args->>'notes', '')), '');
    if clean_code not in ('present', 'absent') then
      raise exception 'Invalid attendance status' using errcode = '22023';
    end if;

    select gs.session_id, gs.group_id, s.session_date
    into session_key, v_source_group_id, date_value
    from public.morning_group_sessions gs
    join public.morning_sessions s on s.id = gs.session_id
    where gs.id = assignment_key and gs.advisor_id = actor;
    if not found then raise exception 'Session assignment not found'; end if;

    if not exists (
      select 1 from public.morning_participants mp
      where mp.assignment_id = assignment_key and mp.intern_id = intern
    ) then
      raise exception 'Intern is not part of this scheduled group session';
    end if;

    insert into public.morning_intern_leaves(advisor_id, session_date, intern_id, status, notes, marked_by, updated_at)
    values (actor, date_value, intern, clean_code, clean_notes, actor, now())
    on conflict (advisor_id, session_date, intern_id) do update
      set status = excluded.status,
          notes = excluded.notes,
          marked_by = actor,
          updated_at = now();

    if clean_code = 'absent' then
      update public.morning_notifications
      set cancelled_at = now()
      where recipient_id = intern
        and assignment_id = assignment_key
        and kind in ('prev_day_reminder', 'same_day_reminder', 'assignment')
        and cancelled_at is null
        and not exists (
          select 1 from public.morning_push_deliveries d
          where d.notification_id = public.morning_notifications.id
            and d.delivered_at is not null
        );
    else
      for rep_rec in
        select id from public.morning_activity_replacements
        where assignment_id = assignment_key
          and original_intern_id = intern
          and advisor_id = actor
          and status = 'active'
      loop
        update public.morning_activity_replacements
        set status = 'cancelled', updated_by = actor, updated_at = now()
        where id = rep_rec.id;

        update public.morning_notifications
        set cancelled_at = now()
        where event_key like 'rep:' || rep_rec.id || ':%'
          and cancelled_at is null
          and not exists (
            select 1 from public.morning_push_deliveries d
            where d.notification_id = public.morning_notifications.id
              and d.delivered_at is not null
          );
      end loop;

      update public.morning_notifications
      set cancelled_at = now()
      where recipient_id = intern
        and event_key = 'leave:' || assignment_key || ':' || intern
        and cancelled_at is null;

      select coalesce(mp.activity, gs.category)
      into category_value
      from public.morning_participants mp
      join public.morning_group_sessions gs on gs.id = mp.assignment_id
      where mp.assignment_id = assignment_key and mp.intern_id = intern;

      perform private.morning_sync_intern_notifications(
        assignment_key,
        session_key,
        date_value,
        intern,
        category_value
      );
    end if;
    return;
  elsif action = 'confirm_replacement' then
    assignment_key := (args->>'assignment_id')::uuid;
    intern := (args->>'original_intern_id')::uuid;
    replacement_intern := (args->>'replacement_intern_id')::uuid;

    if intern = replacement_intern then
      raise exception 'Replacement intern must differ from the absent intern';
    end if;

    select gs.session_id, gs.group_id, s.session_date, coalesce(mp.activity, gs.category)
    into session_key, v_source_group_id, date_value, category_value
    from public.morning_group_sessions gs
    join public.morning_sessions s on s.id = gs.session_id
    join public.morning_participants mp on mp.assignment_id = gs.id and mp.intern_id = intern
    where gs.id = assignment_key and gs.advisor_id = actor and gs.status = 'scheduled';
    if not found then raise exception 'Scheduled assignment or participant not found'; end if;

    if not exists (
      select 1 from public.profiles p
      where p.id = replacement_intern and p.role = 'user' and p.status = 'active'
        and (
          p.advisor_id = actor
          or exists (select 1 from public.morning_advisor_interns a where a.advisor_id = actor and a.intern_id = replacement_intern)
        )
    ) then
      raise exception 'Choose an active intern assigned to you';
    end if;

    if not exists (
      select 1 from public.morning_intern_leaves l
      where l.advisor_id = actor
        and l.session_date = date_value
        and l.intern_id = intern
        and l.status = 'absent'
    ) then
      raise exception 'Mark the original intern as On Leave before confirming a replacement';
    end if;

    if exists (
      select 1 from public.morning_intern_leaves l
      where l.advisor_id = actor
        and l.session_date = date_value
        and l.intern_id = replacement_intern
        and l.status = 'absent'
    ) then
      raise exception 'Selected replacement intern is also marked absent on this date';
    end if;

    if exists (
      select 1 from public.morning_activity_replacements r
      where r.advisor_id = actor
        and r.session_date = date_value
        and r.replacement_intern_id = replacement_intern
        and r.status = 'active'
        and not (r.assignment_id = assignment_key and r.original_intern_id = intern)
    ) then
      raise exception 'Selected replacement intern already has a replacement assignment on this date';
    end if;

    for rep_rec in
      select id from public.morning_activity_replacements
      where assignment_id = assignment_key
        and original_intern_id = intern
        and advisor_id = actor
        and status = 'active'
    loop
      update public.morning_activity_replacements
      set status = 'cancelled', updated_by = actor, updated_at = now()
      where id = rep_rec.id;

      update public.morning_notifications
      set cancelled_at = now()
      where event_key like 'rep:' || rep_rec.id || ':%'
        and cancelled_at is null
        and not exists (
          select 1 from public.morning_push_deliveries d
          where d.notification_id = public.morning_notifications.id
            and d.delivered_at is not null
        );
    end loop;

    select m.group_id
    into v_rep_group_id
    from public.morning_memberships m
    where m.advisor_id = actor
      and m.intern_id = replacement_intern
      and m.group_id <> v_source_group_id
    order by m.updated_at desc
    limit 1;

    insert into public.morning_activity_replacements(
      advisor_id, session_id, assignment_id, session_date,
      source_group_id, replacement_group_id,
      original_intern_id, replacement_intern_id,
      activity, status, created_by, updated_by
    ) values (
      actor, session_key, assignment_key, date_value,
      v_source_group_id, v_rep_group_id,
      intern, replacement_intern,
      category_value, 'active', actor, actor
    )
    returning id into replacement_key;

    perform private.morning_sync_replacement_notifications(
      replacement_key,
      assignment_key,
      session_key,
      date_value,
      intern,
      replacement_intern,
      category_value
    );
    return;
  elsif action = 'cancel_replacement' then
    replacement_key := (args->>'replacement_id')::uuid;
    update public.morning_activity_replacements
    set status = 'cancelled', updated_by = actor, updated_at = now()
    where id = replacement_key and advisor_id = actor and status = 'active';
    if not found then raise exception 'Active replacement not found'; end if;

    update public.morning_notifications
    set cancelled_at = now()
    where event_key like 'rep:' || replacement_key || ':%'
      and cancelled_at is null
      and not exists (
        select 1 from public.morning_push_deliveries d
        where d.notification_id = public.morning_notifications.id
          and d.delivered_at is not null
      );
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

    -- Keep scheduled future group sessions synchronized when removing a member.
    for session_rec in
      select gs.id as assignment_id
      from public.morning_group_sessions gs
      join public.morning_sessions s on s.id = gs.session_id
      where gs.group_id = group_key
        and gs.advisor_id = actor
        and gs.status = 'scheduled'
        and s.status = 'scheduled'
        and s.session_date >= (now() at time zone 'Asia/Kolkata')::date
    loop
      delete from public.morning_participants mp
      where mp.assignment_id = session_rec.assignment_id and mp.intern_id = intern;

      update public.morning_notifications n
      set cancelled_at = now()
      where n.assignment_id = session_rec.assignment_id
        and n.recipient_id = intern
        and n.cancelled_at is null;
    end loop;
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

        if not exists (
          select 1 from public.morning_intern_leaves l
          where l.advisor_id = actor
            and l.session_date = session_rec.session_date
            and l.intern_id = intern
            and l.status = 'absent'
        ) then
          perform private.morning_sync_intern_notifications(
            session_rec.assignment_id,
            session_rec.session_id,
            session_rec.session_date,
            intern,
            category_value
          );
        end if;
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

    insert into public.morning_group_sessions(
      session_id, advisor_id, group_id, group_name, category, content, day_label, scheduled_time, status
    )
    values (
      session_key,
      actor,
      group_key,
      display_group,
      category_value,
      content_value,
      nullif(btrim(coalesce(args->>'day_label', clean_day, '')), ''),
      time '09:00',
      'scheduled'
    )
    on conflict (session_id, group_id) do update
      set group_name = excluded.group_name,
          category = excluded.category,
          content = excluded.content,
          day_label = excluded.day_label,
          scheduled_time = time '09:00',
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
      )
      and not exists (
        select 1 from public.morning_activity_replacements r
        where r.assignment_id = assignment_key
          and r.replacement_intern_id = n.recipient_id
          and r.status = 'active'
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
      if not exists (
        select 1 from public.morning_intern_leaves l
        where l.advisor_id = actor
          and l.session_date = date_value
          and l.intern_id = participant_rec.intern_id
          and l.status = 'absent'
      ) then
        perform private.morning_sync_intern_notifications(
          assignment_key,
          session_key,
          date_value,
          participant_rec.intern_id,
          participant_rec.activity
        );
      end if;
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
        if clean_code = 'cancelled' then
          update public.morning_activity_replacements
          set status = 'cancelled', updated_by = actor, updated_at = now()
          where assignment_id = assignment_key and advisor_id = actor and status = 'active';
        end if;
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
          if clean_code = 'cancelled' then
            update public.morning_activity_replacements
            set status = 'cancelled', updated_by = actor, updated_at = now()
            where session_id = session_key and advisor_id = actor and status = 'active';
          end if;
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
    insert into public.morning_group_sessions(session_id, advisor_id, group_id, group_name, category, content, day_label, scheduled_time)
      values (session_key, actor, group_key, display_group, category_value, content_value, clean_day, time '09:00') returning id into assignment_key;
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
        'Today''s Activity Reminder',
        'Hi ' || coalesce(nullif(btrim(p.full_name), ''), 'Intern') || '! Your assigned activity for ' ||
        to_char(date_value, 'FMMonth FMDD') || ' at 9:00 AM is ' || private.morning_activity_label(participant_rec.activity) || '.',
        'assignment', now(), participant_rec.activity, date_value
      from public.profiles p where p.id = participant_rec.intern_id;

      perform private.morning_sync_intern_notifications(
        assignment_key,
        session_key,
        date_value,
        participant_rec.intern_id,
        participant_rec.activity
      );
    end loop;
  else
    raise exception 'Unknown action';
  end if;
end $$;

commit;
