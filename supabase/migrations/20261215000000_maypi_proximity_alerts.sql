create schema if not exists extensions;
create extension if not exists postgis with schema extensions;

create table maypi_private.proximity_zones (
  user_id uuid primary key references auth.users(id) on delete cascade,
  center extensions.geography(point, 4326) not null,
  radius_m integer not null check (radius_m in (150, 300, 500)),
  installation_id text,
  version uuid not null default gen_random_uuid()
);

create index proximity_zones_center on maypi_private.proximity_zones using gist (center);

create table maypi_private.proximity_alerts (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  route_id uuid not null,
  zone_version uuid not null,
  status text not null default 'pending'
    check (status in ('pending', 'sending', 'sent', 'discarded', 'failed')),
  expires_at timestamptz not null,
  next_attempt_at timestamptz not null default now(),
  attempts integer not null default 0,
  lease_id uuid,
  lease_until timestamptz,
  unique (user_id, route_id)
);

create index proximity_alerts_due
  on maypi_private.proximity_alerts (next_attempt_at)
  where status in ('pending', 'sending');

alter table maypi_private.proximity_zones enable row level security;
alter table maypi_private.proximity_alerts enable row level security;
revoke all on maypi_private.proximity_zones, maypi_private.proximity_alerts
  from public, anon, authenticated;

create function public.maypi_get_proximity_zone()
returns table(latitude double precision, longitude double precision, radius_m integer, registered boolean)
language sql stable security definer set search_path = ''
as $$
  select extensions.st_y(zone.center::extensions.geometry),
         extensions.st_x(zone.center::extensions.geometry), zone.radius_m,
         zone.installation_id is not null
  from maypi_private.proximity_zones as zone
  where zone.user_id = auth.uid();
$$;

create function public.maypi_save_proximity_zone(
  p_latitude double precision, p_longitude double precision,
  p_radius_m integer, p_installation_id text
) returns void language plpgsql security definer set search_path = ''
as $$
declare
  caller uuid := auth.uid();
  new_center extensions.geography(point, 4326);
begin
  if caller is null then
    raise exception using errcode = '42501', message = 'Citizen authentication required';
  end if;
  if p_latitude is null or p_latitude not between -90 and 90
    or p_longitude is null or p_longitude not between -180 and 180
    or p_radius_m is null or p_radius_m not in (150, 300, 500)
    or p_installation_id is null or char_length(p_installation_id) not between 1 and 4096
    or p_installation_id ~ '[[:space:]]' then
    raise exception using errcode = '22023', message = 'Invalid proximity settings';
  end if;

  new_center := extensions.st_setsrid(extensions.st_makepoint(p_longitude, p_latitude), 4326)
    ::extensions.geography;
  insert into maypi_private.proximity_zones as zone (user_id, center, radius_m, installation_id)
    values (caller, new_center, p_radius_m, p_installation_id)
  on conflict (user_id) do update
    set center = excluded.center,
        radius_m = excluded.radius_m,
        installation_id = excluded.installation_id,
        version = case
          when extensions.st_equals(zone.center::extensions.geometry,
                 excluded.center::extensions.geometry)
               and zone.radius_m = excluded.radius_m then zone.version
          else gen_random_uuid()
        end;
end;
$$;

create function public.maypi_refresh_proximity_installation(p_installation_id text)
returns void language plpgsql security definer set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception using errcode = '42501', message = 'Citizen authentication required';
  end if;
  if p_installation_id is null or char_length(p_installation_id) not between 1 and 4096
    or p_installation_id ~ '[[:space:]]' then
    raise exception using errcode = '22023', message = 'Invalid installation ID';
  end if;
  update maypi_private.proximity_zones
  set installation_id = p_installation_id
  where user_id = auth.uid();
end;
$$;

create function public.maypi_disable_proximity_zone()
returns void language sql security definer set search_path = ''
as $$
  delete from maypi_private.proximity_zones where user_id = auth.uid();
$$;

create function maypi_private.enqueue_proximity_alerts()
returns trigger language plpgsql security definer set search_path = ''
as $$
declare
  fix extensions.geography(point, 4326);
begin
  if new.route_id is null or new.last_captured_at <= now() - interval '1 minute' then
    return new;
  end if;

  select extensions.st_setsrid(extensions.st_makepoint(point.longitude, point.latitude), 4326)
           ::extensions.geography
    into strict fix
  from public.maypi_route_points as point
  where point.route_id = new.route_id and point.sequence = new.last_sequence;

  insert into maypi_private.proximity_alerts as alert (user_id, route_id, zone_version, expires_at)
  select zone.user_id, new.route_id, zone.version,
         least(new.last_captured_at, now()) + interval '1 minute'
  from maypi_private.proximity_zones as zone
  where zone.installation_id is not null and extensions.st_dwithin(zone.center, fix, 500)
    and extensions.st_dwithin(zone.center, fix, zone.radius_m)
  on conflict (user_id, route_id) do update
    set status = 'pending', zone_version = excluded.zone_version,
        expires_at = excluded.expires_at, next_attempt_at = now(), attempts = 0,
        lease_id = null, lease_until = null
    where alert.status = 'discarded'
       or (alert.status = 'pending'
          and (alert.zone_version <> excluded.zone_version or alert.expires_at <= now()));
  return new;
end;
$$;

create trigger maypi_proximity_after_position
after update of revision on public.maypi_tracking_state
for each row execute function maypi_private.enqueue_proximity_alerts();

create function public.maypi_claim_proximity_alerts(p_limit integer default 25)
returns table (
  alert_id uuid, claim_id uuid, route_id uuid, installation_id text, expires_at timestamptz
) language plpgsql security definer set search_path = ''
as $$
declare
  active_route uuid;
  latest_fix extensions.geography(point, 4326);
begin
  select state.route_id,
         extensions.st_setsrid(extensions.st_makepoint(point.longitude, point.latitude), 4326)
           ::extensions.geography
    into active_route, latest_fix
  from public.maypi_tracking_state as state
  join public.maypi_route_points as point
    on point.route_id = state.route_id and point.sequence = state.last_sequence
  where state.slot = 1 and state.last_captured_at > now() - interval '1 minute';

  update maypi_private.proximity_alerts as alert
  set status = 'discarded', lease_id = null, lease_until = null
  where (alert.status = 'pending' or (alert.status = 'sending' and alert.lease_until <= now()))
    and (
      alert.expires_at <= now() or alert.route_id is distinct from active_route
      or not exists (
        select 1
        from maypi_private.proximity_zones as zone
        where zone.user_id = alert.user_id and zone.version = alert.zone_version
          and zone.installation_id is not null
          and extensions.st_dwithin(zone.center, latest_fix, zone.radius_m)
      )
    );

  return query
  with candidates as (
    select alert.id, zone.installation_id
    from maypi_private.proximity_alerts as alert
    join maypi_private.proximity_zones as zone
      on zone.user_id = alert.user_id and zone.version = alert.zone_version
    where (alert.status = 'pending' or (alert.status = 'sending' and alert.lease_until <= now()))
      and alert.next_attempt_at <= now() and alert.expires_at > now()
      and alert.route_id = active_route
      and zone.installation_id is not null
      and extensions.st_dwithin(zone.center, latest_fix, zone.radius_m)
    order by alert.expires_at, alert.id
    limit greatest(1, least(p_limit, 25))
    for update of alert skip locked
  )
  update maypi_private.proximity_alerts as alert
  set status = 'sending', lease_id = gen_random_uuid(),
      lease_until = now() + interval '25 seconds', attempts = alert.attempts + 1
  from candidates
  where alert.id = candidates.id
  returning alert.id, alert.lease_id, alert.route_id, candidates.installation_id, alert.expires_at;
end;
$$;

create function public.maypi_complete_proximity_alert(
  p_alert_id uuid, p_claim_id uuid, p_outcome text, p_installation_id text
) returns void language plpgsql security definer set search_path = ''
as $$
declare
  owner_id uuid;
begin
  if p_outcome is null or p_outcome not in ('sent', 'retry', 'invalid_installation', 'discarded', 'failed') then
    raise exception using errcode = '22023', message = 'Invalid delivery outcome';
  end if;

  update maypi_private.proximity_alerts as alert
  set status = case
        when p_outcome = 'invalid_installation' then 'discarded'
        when p_outcome = 'retry' and alert.expires_at > now() then 'pending'
        when p_outcome = 'retry' then 'discarded'
        else p_outcome
      end,
      next_attempt_at = now() + make_interval(secs => 10 * least(alert.attempts, 3)),
      lease_id = null, lease_until = null
  where alert.id = p_alert_id and alert.lease_id = p_claim_id and alert.status = 'sending'
  returning alert.user_id into owner_id;

  if p_outcome = 'invalid_installation' then
    update maypi_private.proximity_zones set installation_id = null
    where user_id = owner_id and installation_id = p_installation_id;
  end if;
end;
$$;

revoke execute on function maypi_private.enqueue_proximity_alerts()
  from public, anon, authenticated;
revoke execute on function
  public.maypi_get_proximity_zone(),
  public.maypi_save_proximity_zone(double precision, double precision, integer, text),
  public.maypi_refresh_proximity_installation(text),
  public.maypi_disable_proximity_zone(),
  public.maypi_claim_proximity_alerts(integer),
  public.maypi_complete_proximity_alert(uuid, uuid, text, text)
  from public, anon, authenticated;

grant execute on function
  public.maypi_get_proximity_zone(),
  public.maypi_save_proximity_zone(double precision, double precision, integer, text),
  public.maypi_refresh_proximity_installation(text),
  public.maypi_disable_proximity_zone()
  to authenticated;

grant execute on function
  public.maypi_claim_proximity_alerts(integer),
  public.maypi_complete_proximity_alert(uuid, uuid, text, text)
  to service_role;
