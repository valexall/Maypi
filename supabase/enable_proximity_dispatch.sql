-- Run as the development project's database owner after setting the Vault secrets.
create extension if not exists pg_cron;
create extension if not exists pg_net;

do $$
begin
  if (
    select count(*) from vault.decrypted_secrets
    where name in ('maypi_proximity_worker_url', 'maypi_proximity_worker_secret')
      and length(decrypted_secret) > 0
  ) <> 2 then
    raise exception 'Set maypi_proximity_worker_url and maypi_proximity_worker_secret in Vault first';
  end if;
end;
$$;

select cron.schedule('maypi-proximity-dispatch', '10 seconds', $job$
  select net.http_post(
    url := (select decrypted_secret from vault.decrypted_secrets where name = 'maypi_proximity_worker_url'),
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'x-maypi-worker-secret',
      (select decrypted_secret from vault.decrypted_secrets where name = 'maypi_proximity_worker_secret')
    ),
    body := '{}'::jsonb,
    timeout_milliseconds := 24000
  )
  where exists (
    select 1 from maypi_private.proximity_alerts
    where next_attempt_at <= now()
      and (status = 'pending' or (status = 'sending' and lease_until <= now()))
  );
$job$);

select cron.schedule('maypi-proximity-cleanup', '17 4 * * *', $job$
  delete from maypi_private.proximity_alerts
  where expires_at < now() - interval '7 days'
    and route_id is distinct from (select route_id from public.maypi_tracking_state where slot = 1);
$job$);
