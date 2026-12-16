begin;

create table public.morning_push_devices (
  id uuid primary key default gen_random_uuid(),
  recipient_id uuid not null references public.profiles(id) on delete cascade,
  installation_id uuid not null unique,
  platform text not null check (platform in ('android','ios')),
  token text not null check (length(token) between 16 and 2048),
  updated_at timestamptz not null default now()
);
create index on public.morning_push_devices(recipient_id);
create table public.morning_push_deliveries (
  notification_id uuid references public.morning_notifications(id) on delete cascade,
  device_id uuid references public.morning_push_devices(id) on delete cascade,
  attempts integer not null default 0,
  available_at timestamptz not null default now(),
  delivered_at timestamptz,
  terminal boolean not null default false,
  primary key(notification_id, device_id)
);
alter table public.morning_push_devices enable row level security;
alter table public.morning_push_deliveries enable row level security;
revoke all on public.morning_push_devices,public.morning_push_deliveries from public,anon,authenticated;
grant select,update on public.morning_push_deliveries to service_role;

create function public.morning_register_push_device(installation uuid, device_platform text, device_token text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'Sign in required' using errcode='42501'; end if;
  if device_token is null then
    delete from public.morning_push_devices where installation_id=installation and recipient_id=auth.uid();
    return;
  end if;
  insert into public.morning_push_devices(recipient_id,installation_id,platform,token)
    values(auth.uid(),installation,device_platform,device_token)
    on conflict(installation_id) do update set token=excluded.token,platform=excluded.platform,updated_at=now()
    where public.morning_push_devices.recipient_id=auth.uid();
  if not found then raise exception 'Installation belongs to another account' using errcode='42501'; end if;
end $$;

create function public.morning_enqueue_push() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.morning_push_deliveries(notification_id,device_id)
    select new.id,id from public.morning_push_devices where recipient_id=new.recipient_id
    on conflict do nothing;
  return null;
end $$;
create trigger morning_enqueue_push after insert on public.morning_notifications
  for each row execute function public.morning_enqueue_push();

create function public.morning_claim_push()
returns table(notification_id uuid,device_id uuid,attempts integer,platform text,token text,title text,message text)
language sql security definer set search_path = '' as $$
  with candidates as (
    select d.notification_id,d.device_id
    from public.morning_push_deliveries d
    join public.morning_notifications n on n.id=d.notification_id
    join public.morning_sessions s on s.id=n.session_id
    join public.morning_push_devices p on p.id=d.device_id and p.recipient_id=n.recipient_id
    where not d.terminal and d.delivered_at is null and d.attempts < 8
      and d.available_at <= now() and s.status='scheduled'
    order by d.available_at
    limit 30 for update of d skip locked
  ), claimed as (
    update public.morning_push_deliveries d
      set attempts=d.attempts+1,available_at=now()+interval '3 minutes'
    from candidates c where d.notification_id=c.notification_id and d.device_id=c.device_id
    returning d.notification_id,d.device_id,d.attempts
  )
  select c.notification_id,c.device_id,c.attempts,p.platform,p.token,n.title,n.message
  from claimed c join public.morning_notifications n on n.id=c.notification_id
  join public.morning_push_devices p on p.id=c.device_id
$$;

revoke all on function public.morning_register_push_device(uuid,text,text),
  public.morning_enqueue_push(),public.morning_claim_push() from public,anon,authenticated;
grant execute on function public.morning_register_push_device(uuid,text,text) to authenticated;
grant execute on function public.morning_claim_push() to service_role;

commit;
