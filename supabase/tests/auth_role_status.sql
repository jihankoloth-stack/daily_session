begin;

-- Everything created by this test is rolled back.
insert into auth.users(id, email, raw_user_meta_data) values
  ('11111111-1111-4111-8111-000000000001', 'admin-rls@example.invalid', '{"full_name":"Admin RLS"}'),
  ('11111111-1111-4111-8111-000000000002', 'advisor-rls@example.invalid', '{"full_name":"Advisor RLS"}'),
  ('11111111-1111-4111-8111-000000000003', 'user-rls@example.invalid', '{"full_name":"User RLS"}'),
  ('11111111-1111-4111-8111-000000000004', 'inactive-rls@example.invalid', '{"full_name":"Inactive RLS"}');

update public.profiles set role = 'admin', status = 'active' where id = '11111111-1111-4111-8111-000000000001';
update public.profiles set role = 'advisor', status = 'active' where id = '11111111-1111-4111-8111-000000000002';
update public.profiles set role = 'advisor', status = 'inactive' where id = '11111111-1111-4111-8111-000000000004';

set local role authenticated;

-- 1. Active admin
set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-000000000001","email":"admin-rls@example.invalid"}';
do $$ begin
  if public.daily_session_current_role() is distinct from 'admin' then
    raise exception 'Active admin check failed';
  end if;
end $$;

-- 2. Email mismatch fails closed
set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-000000000001","email":"wrong-email@example.invalid"}';
do $$ begin
  if public.daily_session_current_role() is not null then
    raise exception 'Email mismatch should return null role';
  end if;
end $$;

-- 3. Active advisor
set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-000000000002","email":"advisor-rls@example.invalid"}';
do $$ begin
  if public.daily_session_current_role() is distinct from 'advisor' then
    raise exception 'Active advisor check failed';
  end if;
end $$;

-- 4. Unauthorized 'user' role cannot write daily_session_records or run morning_command
set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-000000000003","email":"user-rls@example.invalid"}';
do $$ begin
  begin
    perform public.apply_daily_session_changes('[{"kind":"students","id":"s1","action":"set","payload":{"nameLower":"s1"}}]'::jsonb);
    raise exception 'Unauthorized user was allowed to write daily_session_records';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.morning_command('save_group', '{"code":"G1","name":"Group 1"}');
    raise exception 'Unauthorized user was allowed to run morning_command';
  exception when insufficient_privilege then null;
  end;
end $$;

-- 5. Inactive advisor can read own status row, cannot update or access protected tables/commands
set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-000000000004","email":"inactive-rls@example.invalid"}';
do $$ begin
  if public.daily_session_current_role() is not null then
    raise exception 'Inactive user should have null effective role';
  end if;
  if not exists (select 1 from public.profiles where id = '11111111-1111-4111-8111-000000000004' and status = 'inactive') then
    raise exception 'Inactive user should be able to inspect own status';
  end if;
  update public.profiles set full_name = 'Should Fail' where id = (select auth.uid());
  if found then
    raise exception 'Inactive user was allowed to update own profile';
  end if;
  begin
    perform public.morning_command('save_group', '{"code":"G1","name":"Group 1"}');
    raise exception 'Inactive user was allowed to run morning_command';
  exception when insufficient_privilege then null;
  end;
end $$;

rollback;
select 'All DB role, email, status, and RLS checks passed' as result;
