-- Apply after schema.sql. This replaces the earlier Free Fire-only trigger.
begin;

create or replace function public.enforce_esports_registration_capacity()
returns trigger
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  capacity integer;
  accepting_registrations boolean;
begin
  if new.status = 'rejected' then
    return new;
  end if;

  -- Take the tournament lock before counting applications for the remaining slots.
  select max_teams, is_open
    into capacity, accepting_registrations
    from public.events
    where id = new.event_id and slug in ('kalinga-warriors-bgmi', 'kurukshetra-free-fire')
    for no key update;

  if not found then
    return new;
  end if;

  if not accepting_registrations then
    raise exception using errcode = 'PES02', message = 'Tournament registration is closed';
  end if;

  if (select count(*) from public.registrations
      where event_id = new.event_id and status <> 'rejected') >= capacity then
    raise exception using errcode = 'PES01', message = 'Tournament registration is full';
  end if;

  return new;
end;
$$;

revoke execute on function public.enforce_esports_registration_capacity()
  from public, anon, authenticated, service_role;

drop trigger if exists enforce_free_fire_registration_capacity on public.registrations;
drop trigger if exists enforce_esports_registration_capacity on public.registrations;
create trigger enforce_esports_registration_capacity
  before insert on public.registrations
  for each row execute function public.enforce_esports_registration_capacity();

commit;
