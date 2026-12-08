import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { createRequire } from 'node:module';

const require = createRequire(new URL('../.dart_tool/maypi-sql-test/package.json', import.meta.url));
const { PGlite } = require('@electric-sql/pglite');
const db = new PGlite();

const operator = '00000000-0000-4000-8000-000000000001';
const citizen = '00000000-0000-4000-8000-000000000002';
const otherOperator = '00000000-0000-4000-8000-000000000003';
const route = '10000000-0000-4000-8000-000000000001';
const anotherRoute = '10000000-0000-4000-8000-000000000002';
const now = new Date();
const first = now.toISOString();
const second = new Date(now.getTime() + 5000).toISOString();

async function signIn(uid) {
  await db.exec('reset role; set role authenticated');
  await db.query("select set_config('request.jwt.claim.sub', $1, false)", [uid]);
}

async function rows(sql, params) {
  return (await db.query(sql, params)).rows;
}

function denied(operation, code = '42501') {
  return assert.rejects(operation, { code });
}

const start = (id = route) =>
  db.query('select public.maypi_start_route($1, $2, $3, $4)', [id, -13.63, -72.88, first]);
const publish = (sequence, latitude = -13.631) =>
  db.query('select public.maypi_publish_point($1, $2, $3, $4, $5)', [route, sequence, latitude, -72.88, second]);
const finish = (id = route) =>
  db.query('select public.maypi_finish_route($1)', [id]);

try {
  // Simulate the Auth roles and UID claim that Supabase supplies to PostgreSQL.
  await db.exec(`
    create role anon;
    create role authenticated;
    create schema auth;
    create table auth.users (id uuid primary key);
    create function auth.uid() returns uuid language sql stable as
      $$ select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid $$;
    create publication supabase_realtime;
  `);
  await db.exec(await readFile(
    new URL('../supabase/migrations/20261201000000_maypi_tracking.sql', import.meta.url),
    'utf8',
  ));
  await db.query('insert into auth.users values ($1), ($2), ($3)', [operator, citizen, otherOperator]);
  await db.query('insert into maypi_private.operators values ($1), ($2)', [operator, otherOperator]);

  await db.exec('set role anon');
  await denied(rows('select * from public.maypi_tracking_state'));
  await denied(start);

  await signIn(citizen);
  assert.equal((await rows('select public.maypi_is_operator() as allowed'))[0].allowed, false);
  await denied(rows('select * from maypi_private.operators'));
  await denied(start);
  await denied(() => publish(2));
  await denied(finish);

  await signIn(operator);
  assert.equal((await rows('select public.maypi_is_operator() as allowed'))[0].allowed, true);
  await start();
  await start();
  await denied(() => publish(3), '22023');
  await denied(() => publish(2, 91), '22023');
  await publish(2);
  await publish(2);
  await denied(() => publish(2, -13.64), '22023');
  assert.deepEqual(await rows('select sequence from public.maypi_route_points order by sequence'), [
    { sequence: 1 }, { sequence: 2 },
  ]);

  await signIn(otherOperator);
  await denied(() => start(anotherRoute), 'M0001');
  await denied(() => publish(3));
  await denied(finish);

  await signIn(citizen);
  assert.deepEqual(await rows('select route_id, last_sequence from public.maypi_tracking_state'), [
    { route_id: route, last_sequence: 2 },
  ]);
  await denied(rows('delete from public.maypi_route_points'));
  await denied(finish);

  await signIn(operator);
  await finish();
  await finish();
  await denied(start, 'M0002');
  await finish(anotherRoute);
  await denied(() => start(anotherRoute), 'M0002');

  await signIn(citizen);
  assert.deepEqual(await rows('select route_id, last_sequence from public.maypi_tracking_state'), [
    { route_id: null, last_sequence: 0 },
  ]);
  assert.deepEqual(await rows('select sequence from public.maypi_route_points'), []);
  await db.exec('reset role');
  assert.deepEqual(await rows('select sequence from public.maypi_route_points'), []);
  assert.equal((await rows(
    "select count(*)::int as count from pg_publication_tables where pubname = 'supabase_realtime' and tablename = 'maypi_tracking_state'",
  ))[0].count, 1);
  console.log('Migración verificada: roles, ruta única, orden, reintentos y cierre.');
} finally {
  await db.close();
}
