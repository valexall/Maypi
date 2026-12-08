create schema maypi_private;

create table maypi_private.operators (
  user_id uuid primary key references auth.users(id) on delete cascade
);

-- A tombstone prevents a delayed start request from reopening a closed route.
create table maypi_private.closed_routes (
  route_id uuid primary key
);

create table public.maypi_tracking_state (
  slot smallint primary key check (slot = 1),
  route_id uuid,
  operator_id uuid,
  last_sequence integer not null default 0,
  last_captured_at timestamptz,
  revision bigint not null default 0,
  check (
    (route_id is null and operator_id is null and last_sequence = 0 and last_captured_at is null)
    or
    (route_id is not null and operator_id is not null and last_sequence > 0 and last_captured_at is not null)
  )
);

create table public.maypi_route_points (
  route_id uuid not null,
  sequence integer not null check (sequence > 0),
  latitude double precision not null check (latitude between -90 and 90),
  longitude double precision not null check (longitude between -180 and 180),
  captured_at timestamptz not null check (isfinite(captured_at)),
  primary key (route_id, sequence)
);

insert into public.maypi_tracking_state (slot) values (1);

revoke all on schema maypi_private from public, anon, authenticated;
grant usage on schema maypi_private to authenticated;
revoke all on all tables in schema maypi_private from public, anon, authenticated;

alter table public.maypi_tracking_state enable row level security;
alter table public.maypi_route_points enable row level security;
revoke all on public.maypi_tracking_state, public.maypi_route_points from public, anon, authenticated;
grant select on public.maypi_tracking_state, public.maypi_route_points to authenticated;

create policy "Authenticated users can read tracking state"
  on public.maypi_tracking_state for select to authenticated using (true);

create policy "Authenticated users can read active route points"
  on public.maypi_route_points for select to authenticated using (
    route_id = (select state.route_id from public.maypi_tracking_state as state where state.slot = 1)
  );

alter publication supabase_realtime add table public.maypi_tracking_state;

create function maypi_private.is_operator()
returns boolean language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from maypi_private.operators as operators
    where operators.user_id = auth.uid()
  );
$$;

create function maypi_private.write_tracking(
  p_action text,
  p_route_id uuid,
  p_sequence integer,
  p_latitude double precision,
  p_longitude double precision,
  p_captured_at timestamptz
)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  caller uuid := auth.uid();
  state public.maypi_tracking_state%rowtype;
begin
  if not maypi_private.is_operator() then
    raise exception using errcode = '42501', message = 'Operator authorization required';
  end if;
  if p_route_id is null then
    raise exception using errcode = '22023', message = 'Route ID is required';
  end if;

  select * into strict state from public.maypi_tracking_state where slot = 1 for update;

  if p_action = 'finish' then
    if state.route_id = p_route_id then
      if state.operator_id <> caller then
        raise exception using errcode = '42501', message = 'Route belongs to another operator';
      end if;
      delete from public.maypi_route_points where route_id = p_route_id;
      update public.maypi_tracking_state
        set route_id = null, operator_id = null, last_sequence = 0,
            last_captured_at = null, revision = revision + 1
        where slot = 1;
    end if;
    insert into maypi_private.closed_routes values (p_route_id) on conflict do nothing;
    return;
  end if;

  if p_action is null or p_action not in ('start', 'point')
    or p_sequence is null or p_sequence < 1
    or p_latitude is null or p_latitude not between -90 and 90
    or p_longitude is null or p_longitude not between -180 and 180
    or p_captured_at is null or not pg_catalog.isfinite(p_captured_at)
    or p_captured_at > pg_catalog.now() + interval '1 minute' then
    raise exception using errcode = '22023', message = 'Invalid route point';
  end if;

  if p_action = 'start' then
    if p_sequence <> 1 then
      raise exception using errcode = '22023', message = 'Invalid first sequence';
    end if;
    if exists (select 1 from maypi_private.closed_routes where route_id = p_route_id) then
      raise exception using errcode = 'M0002', message = 'Route already closed';
    end if;
    if state.route_id is not null
      and (state.route_id <> p_route_id or state.operator_id <> caller) then
      raise exception using errcode = 'M0001', message = 'Another route is active';
    end if;
  elsif state.route_id is distinct from p_route_id or state.operator_id is distinct from caller then
    raise exception using errcode = '42501', message = 'No active route for this operator';
  end if;

  if p_sequence <= state.last_sequence then
    if exists (
      select 1 from public.maypi_route_points as point
      where point.route_id = p_route_id and point.sequence = p_sequence
        and point.latitude = p_latitude and point.longitude = p_longitude
        and point.captured_at = p_captured_at
    ) then
      return;
    end if;
    raise exception using errcode = '22023', message = 'Sequence already contains a different point';
  end if;

  if p_sequence <> state.last_sequence + 1 or p_captured_at < state.last_captured_at then
    raise exception using errcode = '22023', message = 'Points must be published in order';
  end if;
  insert into public.maypi_route_points (route_id, sequence, latitude, longitude, captured_at)
    values (p_route_id, p_sequence, p_latitude, p_longitude, p_captured_at);
  update public.maypi_tracking_state
    set route_id = p_route_id, operator_id = caller, last_sequence = p_sequence,
        last_captured_at = p_captured_at, revision = revision + 1
    where slot = 1;
end;
$$;

create function public.maypi_is_operator()
returns boolean language sql stable security invoker set search_path = ''
as $$ select maypi_private.is_operator(); $$;

create function public.maypi_start_route(
  p_route_id uuid, p_latitude double precision, p_longitude double precision, p_captured_at timestamptz
)
returns void language sql security invoker set search_path = ''
as $$
  select maypi_private.write_tracking('start', p_route_id, 1, p_latitude, p_longitude, p_captured_at);
$$;

create function public.maypi_publish_point(
  p_route_id uuid, p_sequence integer, p_latitude double precision, p_longitude double precision, p_captured_at timestamptz
)
returns void language sql security invoker set search_path = ''
as $$
  select maypi_private.write_tracking('point', p_route_id, p_sequence, p_latitude, p_longitude, p_captured_at);
$$;

create function public.maypi_finish_route(p_route_id uuid)
returns void language sql security invoker set search_path = ''
as $$ select maypi_private.write_tracking('finish', p_route_id, null, null, null, null); $$;

revoke execute on function
  maypi_private.is_operator(),
  maypi_private.write_tracking(text, uuid, integer, double precision, double precision, timestamptz),
  public.maypi_is_operator(),
  public.maypi_start_route(uuid, double precision, double precision, timestamptz),
  public.maypi_publish_point(uuid, integer, double precision, double precision, timestamptz),
  public.maypi_finish_route(uuid)
from public, anon, authenticated;

grant execute on function
  maypi_private.is_operator(),
  maypi_private.write_tracking(text, uuid, integer, double precision, double precision, timestamptz),
  public.maypi_is_operator(),
  public.maypi_start_route(uuid, double precision, double precision, timestamptz),
  public.maypi_publish_point(uuid, integer, double precision, double precision, timestamptz),
  public.maypi_finish_route(uuid)
to authenticated;
