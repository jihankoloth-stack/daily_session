begin;

create table if not exists public.student_performance_ratings (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references public.profiles(id) on delete cascade,
  group_id uuid not null references public.morning_groups(id) on delete cascade,
  assignment_id uuid references public.morning_group_sessions(id) on delete set null,
  activity text not null check (length(btrim(activity)) between 1 and 80),
  assignment_date date not null,
  body_language_score integer not null check (body_language_score between 0 and 10),
  performance_score integer not null check (performance_score between 0 and 10),
  confidence_score integer not null check (confidence_score between 0 and 10),
  voice_modulation_score integer not null check (voice_modulation_score between 0 and 10),
  overall_score numeric(6,3) not null check (overall_score >= 0 and overall_score <= 10),
  star_rating numeric(6,3) not null check (star_rating >= 0 and star_rating <= 5),
  feedback text check (feedback is null or length(feedback) <= 2000),
  evaluator_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  evaluator_role text not null check (evaluator_role in ('admin', 'advisor')),
  evaluator_name text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint student_performance_ratings_unique_eval
    unique (student_id, group_id, activity, assignment_date, evaluator_id)
);

create index if not exists idx_student_ratings_date_group_student
  on public.student_performance_ratings (assignment_date desc, group_id, student_id);

create index if not exists idx_student_ratings_student_date
  on public.student_performance_ratings (student_id, assignment_date desc, created_at desc);

create index if not exists idx_student_ratings_evaluator_date
  on public.student_performance_ratings (evaluator_id, assignment_date desc);

create index if not exists idx_student_ratings_group_id
  on public.student_performance_ratings (group_id);

create index if not exists idx_student_ratings_assignment_id
  on public.student_performance_ratings (assignment_id);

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
      raise exception 'You can edit only your own evaluation.'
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
  elsif not exists (
    select 1 from public.morning_groups g where g.id = new.group_id
  ) then
    raise exception 'Selected group does not exist.'
      using errcode = '22023';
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

drop trigger if exists student_performance_ratings_before_write
  on public.student_performance_ratings;
create trigger student_performance_ratings_before_write
  before insert or update on public.student_performance_ratings
  for each row execute function public.student_performance_ratings_sync();

drop trigger if exists morning_broadcast on public.student_performance_ratings;
create trigger morning_broadcast
  after insert or update or delete on public.student_performance_ratings
  for each row execute function public.morning_broadcast_change();

alter table public.student_performance_ratings enable row level security;

revoke all on public.student_performance_ratings from public, anon, authenticated;
grant select, insert, update, delete on public.student_performance_ratings to authenticated;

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
      or exists (
        select 1 from public.morning_groups g
        where g.id = group_id and g.advisor_id = (select auth.uid())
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

commit;
