create table if not exists public.morning_intern_leaves (
  id uuid primary key default gen_random_uuid(),
  advisor_id uuid not null references public.profiles(id) on delete cascade,
  session_date date not null,
  intern_id uuid not null references public.profiles(id) on delete cascade,
  status text not null default 'absent' check (status in ('present', 'absent')),
  notes text,
  marked_by uuid not null references public.profiles(id),
  updated_at timestamptz not null default now(),
  unique (advisor_id, session_date, intern_id)
);

create index if not exists idx_morning_intern_leaves_lookup
  on public.morning_intern_leaves (advisor_id, session_date, intern_id);

create table if not exists public.morning_activity_replacements (
  id uuid primary key default gen_random_uuid(),
  advisor_id uuid not null references public.profiles(id) on delete cascade,
  session_id uuid not null references public.morning_sessions(id) on delete cascade,
  assignment_id uuid not null references public.morning_group_sessions(id) on delete cascade,
  session_date date not null,
  source_group_id uuid not null references public.morning_groups(id) on delete cascade,
  replacement_group_id uuid references public.morning_groups(id) on delete set null,
  original_intern_id uuid not null references public.profiles(id) on delete cascade,
  replacement_intern_id uuid not null references public.profiles(id) on delete cascade,
  activity public.morning_category not null,
  status text not null default 'active' check (status in ('active', 'cancelled')),
  created_by uuid not null references public.profiles(id),
  updated_by uuid not null references public.profiles(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (original_intern_id <> replacement_intern_id)
);

create unique index if not exists idx_morning_replacements_one_active_orig
  on public.morning_activity_replacements (assignment_id, original_intern_id)
  where status = 'active';

create unique index if not exists idx_morning_replacements_one_active_rep_date
  on public.morning_activity_replacements (advisor_id, session_date, replacement_intern_id)
  where status = 'active';

create index if not exists idx_morning_replacements_advisor_date
  on public.morning_activity_replacements (advisor_id, session_date);

alter table public.morning_intern_leaves enable row level security;
alter table public.morning_activity_replacements enable row level security;

revoke all on public.morning_intern_leaves from anon, authenticated;
revoke all on public.morning_activity_replacements from anon, authenticated;
grant select on public.morning_intern_leaves to authenticated;
grant select on public.morning_activity_replacements to authenticated;

drop policy if exists morning_intern_leaves_read on public.morning_intern_leaves;
create policy morning_intern_leaves_read
  on public.morning_intern_leaves
  for select
  to authenticated
  using (
    public.daily_session_current_role() = 'admin'
    or (public.daily_session_current_role() = 'advisor' and advisor_id = auth.uid())
    or (public.daily_session_current_role() = 'user' and intern_id = auth.uid())
  );

drop policy if exists morning_activity_replacements_read on public.morning_activity_replacements;
create policy morning_activity_replacements_read
  on public.morning_activity_replacements
  for select
  to authenticated
  using (
    public.daily_session_current_role() = 'admin'
    or (public.daily_session_current_role() = 'advisor' and advisor_id = auth.uid())
    or (
      public.daily_session_current_role() = 'user'
      and (original_intern_id = auth.uid() or replacement_intern_id = auth.uid())
    )
  );

drop trigger if exists morning_broadcast on public.morning_intern_leaves;
create trigger morning_broadcast
  after insert or update or delete on public.morning_intern_leaves
  for each row execute function public.morning_broadcast_change();

drop trigger if exists morning_broadcast on public.morning_activity_replacements;
create trigger morning_broadcast
  after insert or update or delete on public.morning_activity_replacements
  for each row execute function public.morning_broadcast_change();

create or replace function public.morning_can_view_session(target uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists(
    select 1 from public.morning_group_sessions g
    join public.morning_participants p on p.assignment_id = g.id
    where g.session_id = target and p.intern_id = auth.uid()
  ) or exists(
    select 1 from public.morning_activity_replacements r
    where r.session_id = target and r.replacement_intern_id = auth.uid() and r.status = 'active'
  );
$$;

create or replace function public.morning_is_participant(target uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists(
    select 1 from public.morning_participants
    where assignment_id = target and intern_id = auth.uid()
  ) or exists(
    select 1 from public.morning_activity_replacements r
    where r.assignment_id = target and r.replacement_intern_id = auth.uid() and r.status = 'active'
  );
$$;

create or replace function public.morning_suggest_replacement(
  target_assignment_id uuid,
  target_intern_id uuid
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  actor uuid := auth.uid();
  actor_role text := public.daily_session_current_role();
  v_source_group_id uuid;
  v_session_date date;
  v_candidates jsonb;
  v_fallback jsonb;
begin
  if actor is null or actor_role is distinct from 'advisor' then
    raise exception 'Advisor access required' using errcode = '42501';
  end if;

  select gs.group_id, s.session_date
  into v_source_group_id, v_session_date
  from public.morning_group_sessions gs
  join public.morning_sessions s on s.id = gs.session_id
  where gs.id = target_assignment_id
    and gs.advisor_id = actor;

  if not found then
    raise exception 'Group session assignment not found';
  end if;

  with ordered_groups as (
    select
      g.id,
      g.name,
      row_number() over (
        order by
          coalesce(nullif(regexp_replace(g.name, '[^0-9]', '', 'g'), ''), '999999')::int,
          lower(g.name),
          g.created_at,
          g.id
      ) - 1 as grp_idx,
      count(*) over () as grp_count
    from public.morning_groups g
    where g.advisor_id = actor
  ),
  source_pos as (
    select grp_idx, grp_count
    from ordered_groups
    where id = v_source_group_id
  ),
  rotated_groups as (
    select
      og.id,
      og.name,
      ((og.grp_idx - sp.grp_idx + sp.grp_count) % sp.grp_count) as rotation_step
    from ordered_groups og, source_pos sp
    where og.id <> v_source_group_id
  ),
  eligible_pool as (
    select
      rg.id as group_id,
      rg.name as group_name,
      rg.rotation_step,
      p.id as intern_id,
      coalesce(nullif(btrim(p.full_name), ''), split_part(coalesce(p.email, ''), '@', 1), 'Intern') as full_name
    from rotated_groups rg
    join public.morning_memberships m
      on m.group_id = rg.id and m.advisor_id = actor
    join public.profiles p
      on p.id = m.intern_id and p.role = 'user' and p.status = 'active'
    where p.id <> target_intern_id
      and not exists (
        select 1 from public.morning_intern_leaves l
        where l.advisor_id = actor
          and l.session_date = v_session_date
          and l.intern_id = p.id
          and l.status = 'absent'
      )
      and not exists (
        select 1
        from public.morning_participants mp
        join public.morning_group_sessions gs2 on gs2.id = mp.assignment_id
        join public.morning_sessions s2 on s2.id = gs2.session_id
        where mp.intern_id = p.id
          and gs2.advisor_id = actor
          and gs2.status = 'scheduled'
          and s2.status = 'scheduled'
          and s2.session_date = v_session_date
          and not exists (
            select 1 from public.morning_intern_leaves l2
            where l2.advisor_id = actor
              and l2.session_date = v_session_date
              and l2.intern_id = p.id
              and l2.status = 'absent'
          )
      )
      and not exists (
        select 1 from public.morning_activity_replacements r
        where r.advisor_id = actor
          and r.session_date = v_session_date
          and r.replacement_intern_id = p.id
          and r.status = 'active'
          and not (r.assignment_id = target_assignment_id and r.original_intern_id = target_intern_id)
      )
  )
  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'intern_id', ep.intern_id,
        'full_name', ep.full_name,
        'group_id', ep.group_id,
        'group_name', ep.group_name,
        'rotation_step', ep.rotation_step
      )
      order by ep.rotation_step, lower(ep.full_name), ep.intern_id
    ),
    '[]'::jsonb
  )
  into v_candidates
  from eligible_pool ep;

  with all_available as (
    select distinct on (p.id)
      p.id as intern_id,
      coalesce(nullif(btrim(p.full_name), ''), split_part(coalesce(p.email, ''), '@', 1), 'Intern') as full_name,
      m.group_id,
      g.name as group_name
    from public.profiles p
    left join public.morning_memberships m
      on m.intern_id = p.id and m.advisor_id = actor
    left join public.morning_groups g
      on g.id = m.group_id
    where p.role = 'user'
      and p.status = 'active'
      and (
        p.advisor_id = actor
        or exists (select 1 from public.morning_advisor_interns a where a.advisor_id = actor and a.intern_id = p.id)
      )
      and p.id <> target_intern_id
      and not exists (
        select 1 from public.morning_intern_leaves l
        where l.advisor_id = actor
          and l.session_date = v_session_date
          and l.intern_id = p.id
          and l.status = 'absent'
      )
      and not exists (
        select 1 from public.morning_activity_replacements r
        where r.advisor_id = actor
          and r.session_date = v_session_date
          and r.replacement_intern_id = p.id
          and r.status = 'active'
          and not (r.assignment_id = target_assignment_id and r.original_intern_id = target_intern_id)
      )
    order by p.id, (m.group_id is null), g.name
  )
  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'intern_id', aa.intern_id,
        'full_name', aa.full_name,
        'group_id', aa.group_id,
        'group_name', aa.group_name
      )
      order by lower(aa.full_name), aa.intern_id
    ),
    '[]'::jsonb
  )
  into v_fallback
  from all_available aa;

  return jsonb_build_object(
    'suggested', case when jsonb_array_length(v_candidates) > 0 then v_candidates->0 else null end,
    'candidates', v_candidates,
    'fallback_candidates', v_fallback
  );
end;
$$;

revoke all on function public.morning_suggest_replacement(uuid, uuid) from public;
grant execute on function public.morning_suggest_replacement(uuid, uuid) to authenticated;

create or replace function private.morning_sync_replacement_notifications(
  p_replacement_id uuid,
  p_assignment_id uuid,
  p_session_id uuid,
  p_session_date date,
  p_original_intern_id uuid,
  p_replacement_intern_id uuid,
  p_activity public.morning_category
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_rep_name text;
  v_orig_name text;
  v_date_label text := to_char(p_session_date, 'FMMonth FMDD');
  v_act_label text := coalesce(private.morning_activity_label(p_activity), 'Morning Session Activity');
  v_prev_due timestamptz := ((p_session_date - 1)::timestamp + time '19:00') at time zone 'Asia/Kolkata';
  v_same_due timestamptz := (p_session_date::timestamp + time '09:00') at time zone 'Asia/Kolkata';
begin
  select coalesce(nullif(btrim(full_name), ''), nullif(split_part(coalesce(email, ''), '@', 1), ''), 'Intern')
  into v_rep_name
  from public.profiles
  where id = p_replacement_intern_id;

  select coalesce(nullif(btrim(full_name), ''), nullif(split_part(coalesce(email, ''), '@', 1), ''), 'Intern')
  into v_orig_name
  from public.profiles
  where id = p_original_intern_id;

  update public.morning_notifications
  set cancelled_at = now()
  where recipient_id = p_original_intern_id
    and assignment_id = p_assignment_id
    and kind in ('prev_day_reminder', 'same_day_reminder', 'assignment')
    and cancelled_at is null
    and not exists (
      select 1 from public.morning_push_deliveries d
      where d.notification_id = public.morning_notifications.id
        and d.delivered_at is not null
    );

  insert into public.morning_notifications(
    recipient_id, session_id, assignment_id, event_key, title, message, kind, deliver_after, activity, scheduled_date
  ) values (
    p_original_intern_id,
    p_session_id,
    p_assignment_id,
    'leave:' || p_assignment_id || ':' || p_original_intern_id,
    'Leave Recorded',
    'Hi ' || coalesce(v_orig_name, 'Intern') || '! Your ' || v_act_label || ' activity on ' || v_date_label || ' has been reassigned because you are marked on leave.',
    'leave_notice',
    now(),
    p_activity,
    p_session_date
  )
  on conflict (recipient_id, event_key) do update
    set title = excluded.title,
        message = excluded.message,
        activity = excluded.activity,
        scheduled_date = excluded.scheduled_date,
        cancelled_at = null
    where not exists (
      select 1 from public.morning_push_deliveries d
      where d.notification_id = public.morning_notifications.id
        and d.delivered_at is not null
    );

  insert into public.morning_notifications(
    recipient_id, session_id, assignment_id, event_key, title, message, kind, deliver_after, activity, scheduled_date
  ) values (
    p_replacement_intern_id,
    p_session_id,
    p_assignment_id,
    'rep:' || p_replacement_id || ':assigned',
    'Activity Reassigned',
    'Hi ' || coalesce(v_rep_name, 'Intern') || '! You have been assigned ' || v_act_label || ' for ' || v_date_label || ' because the originally assigned intern is on leave. Your activity starts at 9:00 AM.',
    'replacement',
    now(),
    p_activity,
    p_session_date
  )
  on conflict (recipient_id, event_key) do update
    set title = excluded.title,
        message = excluded.message,
        deliver_after = now(),
        activity = excluded.activity,
        scheduled_date = excluded.scheduled_date,
        cancelled_at = null
    where not exists (
      select 1 from public.morning_push_deliveries d
      where d.notification_id = public.morning_notifications.id
        and d.delivered_at is not null
    );

  if v_prev_due > now() then
    insert into public.morning_notifications(
      recipient_id, session_id, assignment_id, event_key, title, message, kind, deliver_after, activity, scheduled_date
    ) values (
      p_replacement_intern_id,
      p_session_id,
      p_assignment_id,
      'rep:' || p_replacement_id || ':prev_day',
      'Tomorrow''s Activity Reminder',
      'Hi ' || coalesce(v_rep_name, 'Intern') || '! You have been assigned an activity for tomorrow at 9:00 AM. Please check your assigned activity and be prepared.',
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
  end if;

  if v_same_due > now() then
    insert into public.morning_notifications(
      recipient_id, session_id, assignment_id, event_key, title, message, kind, deliver_after, activity, scheduled_date
    ) values (
      p_replacement_intern_id,
      p_session_id,
      p_assignment_id,
      'rep:' || p_replacement_id || ':same_day',
      'Today''s Activity Reminder',
      'Good morning ' || coalesce(v_rep_name, 'Intern') || '! Your assigned activity for today is ' || v_act_label || '. Your session starts at 9:00 AM. All the best!',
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
  end if;
end;
$$;
