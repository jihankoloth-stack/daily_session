begin;

-- Everything created by this test is rolled back.
insert into auth.users(id,email,raw_user_meta_data) values
 ('0b9b3357-d1ad-48d5-b64f-d224c7521de0','rbac-check-1@example.invalid','{"role":"admin","full_name":"Profile check"}'),
 ('0b9b3357-d1ad-48d5-b64f-d224c7521de1','rbac-check-2@example.invalid','{"role":"advisor"}');

set local role authenticated;
set local request.jwt.claim.sub = '0b9b3357-d1ad-48d5-b64f-d224c7521de0';
do $$
begin
  if public.daily_session_current_role() is distinct from 'user' then raise exception 'Default role check failed'; end if;
  if exists (select 1 from public.profiles where id = '0b9b3357-d1ad-48d5-b64f-d224c7521de1') then raise exception 'Cross-user profile read allowed'; end if;
  update public.profiles set full_name = 'Updated profile check' where id = (select auth.uid());
  if not found then raise exception 'Own profile update failed'; end if;
  begin
    update public.profiles set role = 'admin' where id = (select auth.uid());
    raise exception 'Role update allowed';
  exception when insufficient_privilege then null;
  end;
  begin
    insert into public.profiles(id,role) values ('0b9b3357-d1ad-48d5-b64f-d224c7521de0','admin');
    raise exception 'Profile insert allowed';
  exception when insufficient_privilege then null;
  end;
  begin
    delete from public.profiles where id = (select auth.uid());
    raise exception 'Profile delete allowed';
  exception when insufficient_privilege then null;
  end;
  perform public.apply_daily_session_changes('[{"kind":"students","id":"policy-check","action":"set","payload":{"nameLower":"policy check"}}]'::jsonb);
  if not exists (select 1 from public.daily_session_records where record_id = 'policy-check') then raise exception 'Own record write failed'; end if;
end $$;

reset role;
update public.profiles set role = 'advisor' where id = '0b9b3357-d1ad-48d5-b64f-d224c7521de0';
set local role authenticated;
do $$ begin
  if public.daily_session_current_role() is distinct from 'advisor' then raise exception 'Dashboard role change was not visible'; end if;
end $$;

set local request.jwt.claim.sub = '0b9b3357-d1ad-48d5-b64f-d224c7521de1';
do $$ begin
  if exists (select 1 from public.daily_session_records where record_id = 'policy-check') then raise exception 'Cross-user record read allowed'; end if;
end $$;

rollback;
select 'RBAC and ownership checks passed' as result;
