begin;

insert into auth.users(id, email, raw_user_meta_data) values
  ('22222222-2222-4222-8222-000000000001', 'db-admin@example.invalid', '{"full_name":"DB Admin"}'),
  ('22222222-2222-4222-8222-000000000002', 'db-adv1@example.invalid', '{"full_name":"DB Advisor One"}'),
  ('22222222-2222-4222-8222-000000000003', 'db-adv2@example.invalid', '{"full_name":"DB Advisor Two"}'),
  ('22222222-2222-4222-8222-000000000004', 'db-adv-inactive@example.invalid', '{"full_name":"DB Inactive Advisor"}');

update public.profiles set role = 'admin', status = 'active' where id = '22222222-2222-4222-8222-000000000001';
update public.profiles set role = 'advisor', status = 'active' where id in ('22222222-2222-4222-8222-000000000002', '22222222-2222-4222-8222-000000000003');
update public.profiles set role = 'advisor', status = 'inactive' where id = '22222222-2222-4222-8222-000000000004';

-- 1. Anon active advisor listing: only active advisors, no PII columns
set local role anon;
do $$ begin
  if not exists (select 1 from public.profiles where id = '22222222-2222-4222-8222-000000000002') then
    raise exception 'Anon should see active advisor';
  end if;
  if exists (select 1 from public.profiles where id in ('22222222-2222-4222-8222-000000000001', '22222222-2222-4222-8222-000000000004')) then
    raise exception 'Anon must not see admin or inactive advisor';
  end if;
  begin
    perform email from public.profiles limit 1;
    raise exception 'Anon was allowed to read email column';
  exception when insufficient_privilege then null;
  end;
end $$;
reset role;

-- 2. Trigger rejects invalid/inactive/admin advisor_id during signup
do $$ begin
  begin
    insert into auth.users(id, email, raw_user_meta_data) values
      ('22222222-2222-4222-8222-000000000099', 'bad-adv@example.invalid',
       '{"full_name":"Bad","role":"admin","advisor_id":"22222222-2222-4222-8222-000000000004"}');
    raise exception 'Trigger accepted inactive advisor';
  exception when invalid_parameter_value then null;
  end;
  begin
    insert into auth.users(id, email, raw_user_meta_data) values
      ('22222222-2222-4222-8222-000000000099', 'bad-adv2@example.invalid',
       '{"full_name":"Bad","role":"admin","advisor_id":"22222222-2222-4222-8222-000000000001"}');
    raise exception 'Trigger accepted admin as advisor';
  exception when invalid_parameter_value then null;
  end;
end $$;

-- 3. Valid signup forces role='user', links advisor_id & morning_advisor_interns
insert into auth.users(id, email, raw_user_meta_data) values
  ('22222222-2222-4222-8222-000000000010', 'db-user1@example.invalid',
   '{"full_name":"User One","phone":"9999999999","role":"admin","advisor_id":"22222222-2222-4222-8222-000000000002"}'),
  ('22222222-2222-4222-8222-000000000011', 'db-user2@example.invalid',
   '{"full_name":"User Two","advisor_id":"22222222-2222-4222-8222-000000000003"}');

do $$ begin
  if not exists (
    select 1 from public.profiles
    where id = '22222222-2222-4222-8222-000000000010'
      and role = 'user' and status = 'active'
      and advisor_id = '22222222-2222-4222-8222-000000000002'
      and phone = '9999999999'
  ) then
    raise exception 'Signup trigger profile creation failed';
  end if;
  if not exists (
    select 1 from public.morning_advisor_interns
    where advisor_id = '22222222-2222-4222-8222-000000000002'
      and intern_id = '22222222-2222-4222-8222-000000000010'
  ) then
    raise exception 'Signup trigger advisor link missing';
  end if;
end $$;

-- 4. Normal User RLS & tamper prevention
set local role authenticated;
set local request.jwt.claims = '{"sub":"22222222-2222-4222-8222-000000000010","email":"db-user1@example.invalid"}';
do $$ begin
  if not exists (select 1 from public.profiles where id = '22222222-2222-4222-8222-000000000002') then
    raise exception 'User should read assigned advisor profile';
  end if;
  if exists (select 1 from public.profiles where id in ('22222222-2222-4222-8222-000000000011', '22222222-2222-4222-8222-000000000003')) then
    raise exception 'User read other user or unassigned advisor';
  end if;
  update public.profiles set full_name = 'User One Updated', phone = '8888888888' where id = (select auth.uid());
  if not found then raise exception 'User own profile update failed'; end if;
  begin
    update public.profiles set role = 'admin' where id = (select auth.uid());
    raise exception 'User modified role';
  exception when insufficient_privilege then null;
  end;
  begin
    update public.profiles set advisor_id = '22222222-2222-4222-8222-000000000003' where id = (select auth.uid());
    raise exception 'User modified advisor_id directly';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.complete_user_signup('User One Updated', '8888888888', '22222222-2222-4222-8222-000000000003');
    raise exception 'User switched advisor via complete_user_signup';
  exception when insufficient_privilege then null;
  end;
end $$;

-- 5. Advisor isolation
set local request.jwt.claims = '{"sub":"22222222-2222-4222-8222-000000000002","email":"db-adv1@example.invalid"}';
do $$ begin
  if not exists (select 1 from public.profiles where id = '22222222-2222-4222-8222-000000000010') then
    raise exception 'Advisor should see assigned user';
  end if;
  if exists (select 1 from public.profiles where id = '22222222-2222-4222-8222-000000000011') then
    raise exception 'Advisor saw another advisor user';
  end if;
end $$;

-- 6. Admin reassignment syncs profiles.advisor_id
set local request.jwt.claims = '{"sub":"22222222-2222-4222-8222-000000000001","email":"db-admin@example.invalid"}';
do $$ begin
  perform public.morning_command('reassign_intern', jsonb_build_object(
    'advisor_id', '22222222-2222-4222-8222-000000000003',
    'previous_advisor_id', '22222222-2222-4222-8222-000000000002',
    'intern_id', '22222222-2222-4222-8222-000000000010'
  ));
  if not exists (
    select 1 from public.profiles
    where id = '22222222-2222-4222-8222-000000000010'
      and advisor_id = '22222222-2222-4222-8222-000000000003'
  ) then
    raise exception 'Admin reassignment did not sync profiles.advisor_id';
  end if;
end $$;

rollback;
select 'All 3-role signup, advisor validation, and RLS checks passed' as result;
