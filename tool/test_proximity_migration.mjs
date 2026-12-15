import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { createRequire } from 'node:module';

const require = createRequire(new URL('../.dart_tool/maypi-sql-test/package.json', import.meta.url));
const { PGlite } = require('@electric-sql/pglite');
const { postgis } = require('@electric-sql/pglite-postgis');
const db = new PGlite({ extensions: { postgis } });

const operator = '00000000-0000-4000-8000-000000000001';
const citizen = '00000000-0000-4000-8000-000000000002';
const otherCitizen = '00000000-0000-4000-8000-000000000003';
const route = '10000000-0000-4000-8000-000000000001';
const nextRoute = '10000000-0000-4000-8000-000000000002';
const insideStart = '10000000-0000-4000-8000-000000000003';
const now = Date.now();
const time = (seconds) => new Date(now + seconds * 1000).toISOString();
const inside = -13.63;
const outside = -13.64;
const longitude = -72.88;

async function asRole(role, user = '') {
  await db.exec('reset role');
  await db.query("select set_config('request.jwt.claim.sub', $1, false)", [user]);
  await db.exec('set role ' + role);
}
const rows = async (sql, args) => (await db.query(sql, args)).rows;
const save = (latitude, radius, fid) => rows(
  'select public.maypi_save_proximity_zone($1, $2, $3, $4)',
  [latitude, longitude, radius, fid],
);
const start = (id, latitude, seconds) => rows(
  'select public.maypi_start_route($1, $2, $3, $4)', [id, latitude, longitude, time(seconds)],
);
const point = (id, sequence, latitude, seconds) => rows(
  'select public.maypi_publish_point($1, $2, $3, $4, $5)',
  [id, sequence, latitude, longitude, time(seconds)],
);
const finish = (id) => rows('select public.maypi_finish_route($1)', [id]);
const claim = () => rows('select * from public.maypi_claim_proximity_alerts()');
const complete = (job, outcome) => rows(
  'select public.maypi_complete_proximity_alert($1, $2, $3, $4)',
  [job.alert_id, job.claim_id, outcome, job.installation_id],
);

try {
  await db.exec(`
    create role anon;
    create role authenticated;
    create role service_role;
    create schema auth;
    create table auth.users (id uuid primary key);
    create function auth.uid() returns uuid language sql stable as
      $$ select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid $$;
    create publication supabase_realtime;
  `);
  for (const name of ['20261201000000_maypi_tracking', '20261215000000_maypi_proximity_alerts']) {
    await db.exec(await readFile(new URL('../supabase/migrations/' + name + '.sql', import.meta.url), 'utf8'));
  }
  await db.query('insert into auth.users values ($1), ($2), ($3)', [operator, citizen, otherCitizen]);
  await db.query('insert into maypi_private.operators values ($1)', [operator]);

  await asRole('authenticated', citizen);
  await assert.rejects(save(inside, 1, 'citizen-fid'), { code: '22023' });
  await save(inside, 300, 'citizen-fid');
  assert.deepEqual(await rows('select * from public.maypi_get_proximity_zone()'),
    [{ latitude: inside, longitude, radius_m: 300, registered: true }]);
  await assert.rejects(rows('select * from maypi_private.proximity_zones'), { code: '42501' });
  await assert.rejects(claim(), { code: '42501' });
  await asRole('authenticated', otherCitizen);
  assert.deepEqual(await rows('select * from public.maypi_get_proximity_zone()'), []);
  await save(-13.66, 150, 'other-fid');

  await asRole('authenticated', operator);
  await start(route, outside, 0);
  await asRole('service_role');
  assert.deepEqual(await claim(), []);

  await asRole('authenticated', operator);
  await point(route, 2, inside, 5);
  await point(route, 2, inside, 5);
  await point(route, 3, outside, 10);
  await asRole('service_role');
  assert.deepEqual(await claim(), [], 'drop the alert after the truck has left');

  await asRole('authenticated', operator);
  await point(route, 4, inside, 15);
  await asRole('service_role');
  const [job] = await claim();
  assert.equal(job.installation_id, 'citizen-fid');
  assert.deepEqual(await claim(), [], 'another dispatch cannot claim the same lease');
  await complete(job, 'retry');
  assert.deepEqual(await claim(), [], 'respect retry delay');
  await asRole('postgres');
  await rows("update maypi_private.proximity_alerts set next_attempt_at = now() where id = $1", [job.alert_id]);
  await asRole('service_role');
  const [retry] = await claim();
  assert.equal(retry.alert_id, job.alert_id);
  assert.notEqual(retry.claim_id, job.claim_id);
  await complete(job, 'failed');
  await complete(retry, 'sent');

  await asRole('authenticated', operator);
  await point(route, 5, outside, 20);
  await point(route, 6, inside, 25);
  await asRole('service_role');
  assert.deepEqual(await claim(), [], 'only one delivered alert per citizen and route');
  await asRole('authenticated', operator);
  await finish(route);
  await start(nextRoute, inside, -90);
  await asRole('service_role');
  assert.deepEqual(await claim(), [], 'old buffered fixes do not alert');

  await asRole('authenticated', operator);
  await point(nextRoute, 2, inside, 0);
  await asRole('authenticated', citizen);
  await save(-13.65, 300, 'citizen-fid');
  await asRole('service_role');
  assert.deepEqual(await claim(), [], 'moving the fence invalidates a pending alert');
  await asRole('authenticated', citizen);
  await save(inside, 300, 'citizen-fid');
  await rows('select public.maypi_disable_proximity_zone()');
  await rows("select public.maypi_refresh_proximity_installation('replacement-fid')");
  assert.deepEqual(await rows('select * from public.maypi_get_proximity_zone()'), []);
  await asRole('authenticated', operator);
  await point(nextRoute, 3, inside, 5);
  await asRole('service_role');
  assert.deepEqual(await claim(), [], 'disabled zones are not recreated by fid refresh');

  await asRole('authenticated', citizen);
  await save(inside, 150, 'old-fid');
  await asRole('authenticated', operator);
  await finish(nextRoute);
  await start(insideStart, inside, 10);
  await asRole('service_role');
  const [insideJob] = await claim();
  assert.equal(insideJob.route_id, insideStart, 'starting inside the zone is eligible');
  assert.equal(insideJob.installation_id, 'old-fid');
  await asRole('authenticated', citizen);
  await rows("select public.maypi_refresh_proximity_installation('new-fid')");
  await asRole('service_role');
  await complete(insideJob, 'invalid_installation');
  await asRole('authenticated', operator);
  await point(insideStart, 2, inside, 15);
  await asRole('service_role');
  const [newJob] = await claim();
  assert.equal(newJob.installation_id, 'new-fid', 'a provider response cannot invalidate a newer registration');
  assert.equal(newJob.alert_id, insideJob.alert_id);
  console.log('Avisos de proximidad verificados con PostGIS.');
} finally {
  await db.close();
}
