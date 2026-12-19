-- Allow Advisors to assign a Morning Session to a newly created group
-- even before interns are added to morning_memberships.
-- Existing RLS, permissions, notifications, replacements, and admin access remain intact.
begin;

do $$
declare
  fn_sql text;
begin
  select pg_get_functiondef('public.morning_command(text, jsonb)'::regprocedure)
    into fn_sql;

  if fn_sql is not null and position('Add active interns to the group first' in fn_sql) > 0 then
    fn_sql := regexp_replace(
      fn_sql,
      'if not exists \(\s*select 1 from public\.morning_memberships m\s*join public\.profiles p on p\.id = m\.intern_id\s*where m\.group_id = group_key and m\.advisor_id = actor and p\.role = ''user'' and p\.status = ''active''\s*\) then\s*raise exception ''Add active interns to the group first'';\s*end if;',
      '-- Simplified workflow: allow assigning a session to a group even with 0 members yet.',
      'i'
    );
    execute fn_sql;
  end if;
end;
$$;

commit;
