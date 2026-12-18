begin;

-- 1. Snapshot group_name on student_performance_ratings so interns always see
-- accurate historical group names even across group changes or RLS boundaries.
alter table public.student_performance_ratings
  add column if not exists group_name text;

alter table public.student_performance_ratings
  disable trigger student_performance_ratings_before_write;

update public.student_performance_ratings r
set group_name = g.name
from public.morning_groups g
where g.id = r.group_id
  and (r.group_name is null or btrim(r.group_name) = '');

alter table public.student_performance_ratings
  enable trigger student_performance_ratings_before_write;

-- 2. Enforce ONE shared evaluation per (student_id, group_id, activity, assignment_date)
-- across Admin and Advisor. Either role may evaluate, never duplicate.
alter table public.student_performance_ratings
  drop constraint if exists student_performance_ratings_unique_eval;

alter table public.student_performance_ratings
  add constraint student_performance_ratings_unique_eval
    unique (student_id, group_id, activity, assignment_date);

create index if not exists idx_student_ratings_student_updated
  on public.student_performance_ratings (student_id, updated_at desc);

-- 3. Tighten ratings sync trigger: prevent overwriting another evaluator's
-- rating, snapshot group_name & evaluator_name, enforce advisor-intern scope.
create or replace function public.student_performance_ratings_sync()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
declare
  actor uuid := (select auth.uid());
  actor_role text := public.daily_session_current_role();
  actor_name text;
  resolved_group_name text;
begin
  if actor is null or actor_role not in ('admin', 'advisor') then
    raise exception 'Only active Admin or Advisor accounts can submit ratings.'
      using errcode = '42501';
  end if;

  if tg_op = 'INSERT' then
    new.evaluator_id := actor;
    new.evaluator_role := actor_role;
  else
    if old.evaluator_id is distinct from actor then
      raise exception 'This evaluation was submitted by another evaluator and cannot be overwritten.'
        using errcode = '42501';
    end if;
    new.evaluator_id := old.evaluator_id;
    new.evaluator_role := old.evaluator_role;
    new.student_id := old.student_id;
    new.group_id := old.group_id;
    new.activity := old.activity;
    new.assignment_date := old.assignment_date;
  end if;

  if not exists (
    select 1 from public.profiles p
    where p.id = new.student_id and p.role = 'user'
  ) then
    raise exception 'Selected student profile is invalid.'
      using errcode = '22023';
  end if;

  select g.name
  into resolved_group_name
  from public.morning_groups g
  where g.id = new.group_id;

  if resolved_group_name is null then
    raise exception 'Selected group does not exist.'
      using errcode = '22023';
  end if;

  if actor_role = 'advisor' then
    if not exists (
      select 1 from public.morning_groups g
      where g.id = new.group_id and g.advisor_id = actor
    ) then
      raise exception 'Advisors can evaluate only their own groups.'
        using errcode = '42501';
    end if;

    if not exists (
      select 1 from public.morning_advisor_interns ai
      where ai.advisor_id = actor and ai.intern_id = new.student_id
    ) and not exists (
      select 1 from public.profiles p
      where p.id = new.student_id and p.advisor_id = actor
    ) then
      raise exception 'Advisors can evaluate only interns assigned to them.'
        using errcode = '42501';
    end if;
  end if;

  if tg_op = 'INSERT' and exists (
    select 1
    from public.student_performance_ratings r
    where r.student_id = new.student_id
      and r.group_id = new.group_id
      and r.activity = btrim(new.activity)
      and r.assignment_date = new.assignment_date
  ) then
    raise exception 'An evaluation has already been submitted for this intern, group, activity, and date.'
      using errcode = '23505';
  end if;

  select coalesce(
    nullif(btrim(p.full_name), ''),
    nullif(split_part(coalesce(p.email, ''), '@', 1), ''),
    initcap(actor_role)
  )
  into actor_name
  from public.profiles p
  where p.id = actor;

  new.activity := btrim(new.activity);
  new.group_name := resolved_group_name;
  new.feedback := nullif(btrim(coalesce(new.feedback, '')), '');
  new.evaluator_name := coalesce(actor_name, initcap(actor_role));
  new.overall_score := (
    new.body_language_score
    + new.performance_score
    + new.confidence_score
    + new.voice_modulation_score
  )::numeric / 4.0;
  new.star_rating := new.overall_score / 2.0;
  new.updated_at := now();

  return new;
end;
$$;

-- 4. Strengthen RLS policies on student_performance_ratings so Advisors also
-- verify intern assignment at RLS level and Users strictly read only their own.
drop policy if exists ratings_select on public.student_performance_ratings;
create policy ratings_select
  on public.student_performance_ratings
  for select
  to authenticated
  using (
    public.daily_session_current_role() = 'admin'
    or (
      public.daily_session_current_role() = 'advisor'
      and exists (
        select 1 from public.morning_groups g
        where g.id = group_id and g.advisor_id = (select auth.uid())
      )
    )
    or (
      public.daily_session_current_role() = 'user'
      and student_id = (select auth.uid())
    )
  );

drop policy if exists ratings_insert on public.student_performance_ratings;
create policy ratings_insert
  on public.student_performance_ratings
  for insert
  to authenticated
  with check (
    evaluator_id = (select auth.uid())
    and evaluator_role = public.daily_session_current_role()
    and public.daily_session_current_role() in ('admin', 'advisor')
    and (
      public.daily_session_current_role() = 'admin'
      or (
        exists (
          select 1 from public.morning_groups g
          where g.id = group_id and g.advisor_id = (select auth.uid())
        )
        and (
          exists (
            select 1 from public.morning_advisor_interns ai
            where ai.advisor_id = (select auth.uid()) and ai.intern_id = student_id
          )
          or exists (
            select 1 from public.profiles p
            where p.id = student_id and p.advisor_id = (select auth.uid())
          )
        )
      )
    )
  );

drop policy if exists ratings_update on public.student_performance_ratings;
create policy ratings_update
  on public.student_performance_ratings
  for update
  to authenticated
  using (
    evaluator_id = (select auth.uid())
    and evaluator_role = public.daily_session_current_role()
    and public.daily_session_current_role() in ('admin', 'advisor')
    and (
      public.daily_session_current_role() = 'admin'
      or exists (
        select 1 from public.morning_groups g
        where g.id = group_id and g.advisor_id = (select auth.uid())
      )
    )
  )
  with check (
    evaluator_id = (select auth.uid())
    and evaluator_role = public.daily_session_current_role()
    and public.daily_session_current_role() in ('admin', 'advisor')
    and (
      public.daily_session_current_role() = 'admin'
      or exists (
        select 1 from public.morning_groups g
        where g.id = group_id and g.advisor_id = (select auth.uid())
      )
    )
  );

drop policy if exists ratings_delete on public.student_performance_ratings;
create policy ratings_delete
  on public.student_performance_ratings
  for delete
  to authenticated
  using (
    evaluator_id = (select auth.uid())
    and evaluator_role = public.daily_session_current_role()
    and public.daily_session_current_role() in ('admin', 'advisor')
    and (
      public.daily_session_current_role() = 'admin'
      or exists (
        select 1 from public.morning_groups g
        where g.id = group_id and g.advisor_id = (select auth.uid())
      )
    )
  );

-- 5. Extend morning_notifications for Rating notifications & deep linking.
alter table public.morning_notifications
  add column if not exists rating_id uuid references public.student_performance_ratings(id) on delete cascade;

alter table public.morning_notifications
  alter column session_id drop not null;

alter table public.morning_notifications
  drop constraint if exists morning_notifications_kind_check,
  add constraint morning_notifications_kind_check
    check (kind in (
      'assignment',
      'prev_day_reminder',
      'same_day_reminder',
      'advisor_session',
      'advisor_reminder',
      'replacement',
      'leave_notice',
      'rating'
    ));

create index if not exists idx_morning_notifications_rating_id
  on public.morning_notifications (rating_id);

create index if not exists idx_morning_notifications_recipient_kind_created
  on public.morning_notifications (recipient_id, kind, created_at desc);

-- 6. Automatically notify the evaluated intern when a rating is submitted/updated.
create or replace function public.student_performance_ratings_notify()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_session_id uuid;
  v_activity public.morning_category;
  v_title text;
  v_message text;
begin
  if (select auth.uid()) is null then
    return null;
  end if;

  if tg_op = 'UPDATE' then
    if old.body_language_score = new.body_language_score
       and old.performance_score = new.performance_score
       and old.confidence_score = new.confidence_score
       and old.voice_modulation_score = new.voice_modulation_score
       and old.feedback is not distinct from new.feedback then
      return null;
    end if;
    v_title := 'Performance Rating Updated';
    v_message := 'Your performance evaluation has been updated. Check your latest session rating and feedback.';
  else
    v_title := 'New Performance Rating';
    v_message := 'Your performance evaluation is available. Check your latest session rating and feedback.';
  end if;

  if new.assignment_id is not null then
    select gs.session_id
    into v_session_id
    from public.morning_group_sessions gs
    where gs.id = new.assignment_id;
  end if;

  v_activity := case
    when new.activity in (
      'national_news',
      'international_news',
      'word_of_the_day',
      'topic',
      'quote',
      'host',
      'tech_related_news',
      'self_introduction'
    ) then new.activity::public.morning_category
    else null
  end;

  insert into public.morning_notifications (
    recipient_id,
    session_id,
    assignment_id,
    rating_id,
    kind,
    activity,
    scheduled_date,
    event_key,
    title,
    message,
    deliver_after
  )
  values (
    new.student_id,
    v_session_id,
    new.assignment_id,
    new.id,
    'rating',
    v_activity,
    new.assignment_date,
    'rating:' || new.id::text,
    v_title,
    v_message,
    now()
  )
  on conflict (recipient_id, event_key) do update
    set session_id = excluded.session_id,
        assignment_id = excluded.assignment_id,
        rating_id = excluded.rating_id,
        activity = excluded.activity,
        scheduled_date = excluded.scheduled_date,
        title = excluded.title,
        message = excluded.message,
        read_at = null,
        cancelled_at = null,
        deliver_after = now(),
        created_at = now();

  return null;
end;
$$;

revoke all on function public.student_performance_ratings_notify()
  from public, anon, authenticated;

drop trigger if exists student_performance_ratings_after_write
  on public.student_performance_ratings;
create trigger student_performance_ratings_after_write
  after insert or update on public.student_performance_ratings
  for each row execute function public.student_performance_ratings_notify();

-- 7. Allow push outbox claimer to deliver immediate rating notifications even
-- after a session is completed or when session_id is nullable.
create or replace function public.morning_claim_push()
returns table(notification_id uuid, device_id uuid, attempts integer, platform text, token text, title text, message text)
language sql
security definer
set search_path = ''
as $$
  with candidates as (
    select d.notification_id, d.device_id
    from public.morning_push_deliveries d
    join public.morning_notifications n on n.id = d.notification_id
    left join public.morning_sessions s on s.id = n.session_id
    left join public.morning_group_sessions gs on gs.id = n.assignment_id
    join public.morning_push_devices p on p.id = d.device_id and p.recipient_id = n.recipient_id
    where not d.terminal
      and d.delivered_at is null
      and d.attempts < 8
      and d.available_at <= now()
      and n.cancelled_at is null
      and n.deliver_after <= now()
      and (
        n.kind = 'rating'
        or (
          s.status = 'scheduled'
          and (n.assignment_id is null or gs.status = 'scheduled')
        )
      )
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

revoke all on function public.morning_claim_push() from public, anon, authenticated;
grant execute on function public.morning_claim_push() to service_role;

commit;
