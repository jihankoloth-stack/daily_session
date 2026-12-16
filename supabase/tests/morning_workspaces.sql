begin;
insert into auth.users(id,email) values
 ('7460adb3-cabb-43e3-aa42-000000000001','morning-admin@example.invalid'),
 ('7460adb3-cabb-43e3-aa42-000000000002','morning-advisor@example.invalid'),
 ('7460adb3-cabb-43e3-aa42-000000000003','morning-intern@example.invalid'),
 ('7460adb3-cabb-43e3-aa42-000000000004','morning-other-advisor@example.invalid'),
 ('7460adb3-cabb-43e3-aa42-000000000005','morning-other-intern@example.invalid');
update public.profiles set role='admin' where id='7460adb3-cabb-43e3-aa42-000000000001';
update public.profiles set role='advisor' where id in
 ('7460adb3-cabb-43e3-aa42-000000000002','7460adb3-cabb-43e3-aa42-000000000004');

set local role authenticated;
set local request.jwt.claim.sub='7460adb3-cabb-43e3-aa42-000000000002';
select public.morning_register_push_device(
  '7460adb3-cabb-43e3-aa42-000000000010', 'android', 'rollback-fixture-device-token'
);
set local request.jwt.claim.sub='7460adb3-cabb-43e3-aa42-000000000001';
do $$
declare tomorrow date := (now() at time zone 'Asia/Kolkata')::date + 1;
begin
  perform public.morning_command('assign_interns', jsonb_build_object(
    'advisor_id','7460adb3-cabb-43e3-aa42-000000000002',
    'intern_ids',jsonb_build_array('7460adb3-cabb-43e3-aa42-000000000003','7460adb3-cabb-43e3-aa42-000000000005')));
  if (select count(*) from public.morning_advisor_interns where advisor_id='7460adb3-cabb-43e3-aa42-000000000002') <> 2 then
    raise exception 'Batch intern assignment failed';
  end if;
  perform public.morning_command('schedule', jsonb_build_object(
    'advisor_id','7460adb3-cabb-43e3-aa42-000000000002','date',tomorrow));
  begin
    perform public.morning_command('schedule', jsonb_build_object(
      'advisor_id','7460adb3-cabb-43e3-aa42-000000000004','date',tomorrow));
    raise exception 'Duplicate date allowed';
  exception when unique_violation then null;
  end;
end $$;

set local request.jwt.claim.sub='7460adb3-cabb-43e3-aa42-000000000002';
do $$
declare
  g uuid;
  s uuid;
begin
  if not exists(select 1 from public.morning_notifications where recipient_id=auth.uid()
    and event_key like 'assigned:%') then raise exception 'Advisor notification missing'; end if;
  perform public.morning_command('save_group','{"code":"G1","name":"Morning 1"}');
  begin
    perform public.morning_command('save_group','{"code":"g1","name":"Different"}');
    raise exception 'Duplicate group allowed';
  exception when unique_violation then null;
  end;
  select id into strict g from public.morning_groups where advisor_id=auth.uid() and code='G1';
  select id into strict s from public.morning_sessions where advisor_id=auth.uid() and status='scheduled';
  perform public.morning_command('set_group',jsonb_build_object('group_id',g,'intern_id','7460adb3-cabb-43e3-aa42-000000000003'));
  perform public.morning_command('set_group',jsonb_build_object('group_id',g,'intern_id','7460adb3-cabb-43e3-aa42-000000000005'));
  perform public.morning_command('assign_topic','{"intern_id":"7460adb3-cabb-43e3-aa42-000000000003","category":"quote","content":"Test content"}');
  perform public.morning_command('publish_group',jsonb_build_object('session_id',s,'group_id',g,'category','national_news','content','Test news'));
  begin
    perform public.morning_command('schedule','{}');
    raise exception 'Advisor allowed to schedule';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.morning_claim_push();
    raise exception 'Intern allowed to claim push jobs';
  exception when insufficient_privilege then null;
  end;
end $$;

set local request.jwt.claim.sub='7460adb3-cabb-43e3-aa42-000000000004';
do $$ begin
  if exists(select 1 from public.morning_advisor_interns) then raise exception 'Advisor isolation failed'; end if;
end $$;

set local request.jwt.claim.sub='7460adb3-cabb-43e3-aa42-000000000003';
do $$ begin
  if (select count(*) from public.morning_topics) <> 1 then raise exception 'Intern topic missing'; end if;
  if (select count(*) from public.morning_group_sessions) <> 1 then raise exception 'Intern group session missing'; end if;
  if (select count(*) from public.morning_notifications where event_key like 'group:%') <> 1 then raise exception 'Intern notification missing'; end if;
  if exists(select 1 from public.profiles where id='7460adb3-cabb-43e3-aa42-000000000005') then raise exception 'Intern private data exposed'; end if;
  begin
    perform public.morning_command('set_group','{}');
    raise exception 'Intern allowed to edit membership';
  exception when insufficient_privilege then null;
  end;
end $$;

reset role;
select public.morning_queue_reminders();
select public.morning_queue_reminders();
do $$ begin
  if (select count(*) from public.morning_notifications where recipient_id='7460adb3-cabb-43e3-aa42-000000000002'
    and event_key like 'reminder:%') <> 1 then raise exception 'Reminder deduplication failed'; end if;
  if (select count(*) from public.morning_claim_push()) <> 2 then
    raise exception 'Expected an assignment and reminder push job';
  end if;
  if exists(select 1 from public.morning_claim_push()) then raise exception 'Push lease was claimed twice'; end if;
end $$;
rollback;
select 'Morning workflow checks passed' as result;
