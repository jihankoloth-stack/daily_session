create table if not exists public.evening_session_topics (
  id uuid primary key default gen_random_uuid(),
  topic text not null check (length(btrim(topic)) > 0),
  scheduled_date date not null,
  created_by uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_evening_session_topics_date
  on public.evening_session_topics (scheduled_date asc, created_at asc);

alter table public.evening_session_topics enable row level security;

revoke all on public.evening_session_topics from anon;
grant select, insert, update, delete on public.evening_session_topics to authenticated;

drop policy if exists evening_session_topics_admin_all on public.evening_session_topics;
create policy evening_session_topics_admin_all
  on public.evening_session_topics
  for all
  to authenticated
  using (public.daily_session_current_role() = 'admin')
  with check (public.daily_session_current_role() = 'admin');
