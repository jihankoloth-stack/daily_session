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
      'leave_notice'
    ));
