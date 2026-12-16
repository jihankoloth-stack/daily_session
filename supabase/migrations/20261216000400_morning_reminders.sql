begin;
create extension if not exists pg_cron with schema pg_catalog;

-- Poll during the 4 PM hour so a transient failure can be retried.
-- The reminder function deduplicates on recipient and session.
select cron.schedule(
  'morning-advisor-reminders',
  '*/5 * * * *',
  $job$select public.morning_queue_reminders()
  where extract(hour from now() at time zone 'Asia/Kolkata') = 16;$job$
);

commit;
