begin;

-- Add phone and advisor_id foreign key to public.profiles
alter table public.profiles
  add column if not exists phone text;

alter table public.profiles
  add column if not exists advisor_id uuid references public.profiles(id) on delete set null;

alter table public.profiles
  drop constraint if exists profiles_advisor_not_self;

alter table public.profiles
  add constraint profiles_advisor_not_self
  check (advisor_id is null or advisor_id <> id);

create index if not exists profiles_advisor_id_idx
  on public.profiles (advisor_id)
  where advisor_id is not null;

-- Backfill advisor_id from existing morning_advisor_interns links
update public.profiles p
set advisor_id = m.advisor_id
from public.morning_advisor_interns m
where m.intern_id = p.id
  and p.role = 'user'
  and p.advisor_id is null;

-- Strict column-level grants on public.profiles:
-- anon may only read active advisor id/full_name/role/status for Signup dropdown.
-- authenticated may update only full_name, phone, photo_url (never role, status, or advisor_id).
revoke all on public.profiles from public, anon, authenticated;
grant select (id, full_name, role, status) on public.profiles to anon;
grant select on public.profiles to authenticated;
grant update (full_name, phone, photo_url) on public.profiles to authenticated;

drop policy if exists profiles_list_active_advisors_anon on public.profiles;
create policy profiles_list_active_advisors_anon on public.profiles
  for select to anon
  using (role = 'advisor' and status = 'active');

drop policy if exists profiles_update_own on public.profiles;
create policy profiles_update_own on public.profiles
  for update to authenticated
  using (
    (select auth.uid()) = id
    and public.daily_session_current_role() in ('admin', 'advisor', 'user')
  )
  with check (
    (select auth.uid()) = id
    and public.daily_session_current_role() in ('admin', 'advisor', 'user')
  );

-- Update auth.users -> public.profiles trigger:
-- Always forces role = 'user' and status = 'active' on signup, and validates advisor_id when provided.
create or replace function public.daily_session_sync_profile()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_full_name text;
  v_phone text;
  v_advisor_raw text;
  v_advisor uuid;
begin
  if tg_op = 'INSERT' then
    v_full_name := nullif(btrim(left(coalesce(new.raw_user_meta_data ->> 'full_name', ''), 200)), '');
    v_phone := nullif(btrim(left(coalesce(new.raw_user_meta_data ->> 'phone', ''), 40)), '');
    v_advisor_raw := nullif(btrim(coalesce(new.raw_user_meta_data ->> 'advisor_id', '')), '');

    if v_advisor_raw is not null then
      begin
        v_advisor := v_advisor_raw::uuid;
      exception when invalid_text_representation then
        raise exception 'Selected advisor is invalid.' using errcode = '22023';
      end;

      if v_advisor = new.id or not exists (
        select 1 from public.profiles
        where id = v_advisor
          and role = 'advisor'
          and status = 'active'
      ) then
        raise exception 'Selected advisor is invalid or inactive.' using errcode = '22023';
      end if;
    end if;

    insert into public.profiles (id, email, full_name, phone, role, advisor_id, status)
    values (new.id, new.email, v_full_name, v_phone, 'user', v_advisor, 'active')
    on conflict (id) do nothing;

    if v_advisor is not null then
      insert into public.morning_advisor_interns (advisor_id, intern_id)
      values (v_advisor, new.id)
      on conflict do nothing;
    end if;
  else
    update public.profiles set email = new.email where id = new.id;
  end if;
  return new;
end;
$$;

-- Backend RPC to validate and complete/retry Normal User profile creation after Supabase Auth signup.
create or replace function public.complete_user_signup(
  p_full_name text,
  p_phone text default null,
  p_advisor_id uuid default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_email text;
  v_existing_role text;
  v_existing_status text;
  v_existing_advisor uuid;
  v_clean_name text := nullif(btrim(left(coalesce(p_full_name, ''), 200)), '');
  v_clean_phone text := nullif(btrim(left(coalesce(p_phone, ''), 40)), '');
begin
  if v_uid is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  if v_clean_name is null or length(v_clean_name) < 2 then
    raise exception 'Full name is required.' using errcode = '22023';
  end if;

  if p_advisor_id is null or p_advisor_id = v_uid or not exists (
    select 1 from public.profiles
    where id = p_advisor_id
      and role = 'advisor'
      and status = 'active'
  ) then
    raise exception 'Selected advisor is invalid or inactive.' using errcode = '22023';
  end if;

  select email into v_email from auth.users where id = v_uid;
  if v_email is null then
    raise exception 'Authenticated user record not found.' using errcode = '42501';
  end if;

  select role, status, advisor_id
  into v_existing_role, v_existing_status, v_existing_advisor
  from public.profiles
  where id = v_uid
  for update;

  if found then
    if v_existing_role is distinct from 'user' then
      raise exception 'Only normal user accounts can complete signup.' using errcode = '42501';
    end if;
    if v_existing_status is distinct from 'active' then
      raise exception 'Your account is currently inactive.' using errcode = '42501';
    end if;
    if v_existing_advisor is not null and v_existing_advisor is distinct from p_advisor_id then
      raise exception 'Assigned advisor cannot be changed. Contact the Administrator.' using errcode = '42501';
    end if;

    update public.profiles
    set full_name = v_clean_name,
        phone = coalesce(v_clean_phone, phone),
        email = v_email,
        advisor_id = p_advisor_id
    where id = v_uid;
  else
    insert into public.profiles (id, email, full_name, phone, role, advisor_id, status)
    values (v_uid, v_email, v_clean_name, v_clean_phone, 'user', p_advisor_id, 'active');
  end if;

  insert into public.morning_advisor_interns (advisor_id, intern_id)
  values (p_advisor_id, v_uid)
  on conflict do nothing;
end;
$$;

-- Update profile relationship visibility so Normal Users can view their assigned active Advisor
-- and Advisors can view their assigned active Normal Users.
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
      where id = target and role in ('admin', 'advisor', 'user')
    )
    when 'advisor' then exists(
      select 1 from public.profiles p
      where p.id = target
        and p.role = 'user'
        and p.status = 'active'
        and (
          p.advisor_id = (select auth.uid())
          or exists(
            select 1 from public.morning_advisor_interns a
            where a.advisor_id = (select auth.uid()) and a.intern_id = target
          )
        )
    )
    when 'user' then exists(
      select 1 from public.profiles p
      where p.id = target
        and p.role = 'advisor'
        and p.status = 'active'
        and (
          exists(
            select 1 from public.profiles self
            where self.id = (select auth.uid()) and self.advisor_id = target
          )
          or exists(
            select 1 from public.morning_advisor_interns a
            where a.intern_id = (select auth.uid()) and a.advisor_id = target
          )
        )
    )
    else false end
$$;

-- Keep profiles.advisor_id synchronized when Admin assigns, reassigns, or removes an intern.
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

revoke all on function
  public.daily_session_sync_profile(),
  public.complete_user_signup(text, text, uuid),
  public.morning_can_read_profile(uuid),
  public.morning_command(text, jsonb)
from public, anon, authenticated;

grant execute on function
  public.complete_user_signup(text, text, uuid),
  public.morning_can_read_profile(uuid),
  public.morning_command(text, jsonb)
to authenticated;

commit;
