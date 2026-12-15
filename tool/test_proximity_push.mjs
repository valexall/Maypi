import assert from 'node:assert/strict';
import { generateKeyPairSync } from 'node:crypto';
import test from 'node:test';
import { pushMessage, sendProximityAlert } from '../supabase/functions/maypi-proximity/fcm.ts';

const claim = {
  alert_id: '30000000-0000-4000-8000-000000000001',
  claim_id: '30000000-0000-4000-8000-000000000002',
  route_id: '30000000-0000-4000-8000-000000000003',
  installation_id: 'test-token',
  expires_at: new Date(Date.now() + 20000).toISOString(),
};

test('the FCM payload has an expiring, high priority notification without coordinates', () => {
  const { message } = pushMessage(claim, Date.parse(claim.expires_at) - 12000);
  assert.equal(message.fid, claim.installation_id);
  assert.equal(message.android.ttl, '12s');
  assert.equal(message.android.priority, 'HIGH');
  assert.equal(message.android.notification.tag, claim.alert_id);
  assert.deepEqual(Object.keys(message.data), ['kind', 'alert_id', 'expires_at']);
  assert.equal(pushMessage(claim, Date.parse(claim.expires_at)), null);
});

test('FCM failures distinguish retryable errors and invalid installations', async () => {
  const send = (status, contents = {}) => async () => Response.json(contents, { status });
  assert.equal(await sendProximityAlert('test', 'token', claim, send(200)), 'sent');
  assert.equal(await sendProximityAlert('test', 'token', claim, send(429)), 'retry');
  assert.equal(await sendProximityAlert('test', 'token', claim, send(503)), 'retry');
  assert.equal(await sendProximityAlert('test', 'token', claim, send(400)), 'failed');
  assert.equal(await sendProximityAlert('test', 'token', claim, send(404, {
    error: { details: [{ errorCode: 'UNREGISTERED' }] },
  })), 'invalid_installation');
  assert.equal(await sendProximityAlert('test', 'token', claim, async () => {
    throw new Error('network offline');
  }), 'retry');
});

test('dispatch authenticates the caller, claims an alert, sends it and accepts an empty RPC reply', async (t) => {
  const { privateKey } = generateKeyPairSync('rsa', {
    modulusLength: 2048,
    privateKeyEncoding: { type: 'pkcs8', format: 'pem' },
    publicKeyEncoding: { type: 'spki', format: 'pem' },
  });
  let dispatch;
  const environment = {
    MAYPI_PROXIMITY_WORKER_SECRET: 'local-worker-test-secret',
    MAYPI_FCM_SERVICE_ACCOUNT: JSON.stringify({
      client_email: 'worker@example.invalid',
      private_key: privateKey,
      project_id: 'test-project',
    }),
    SUPABASE_URL: 'https://supabase.example.invalid',
    SUPABASE_SERVICE_ROLE_KEY: 'local-service-role',
  };
  t.mock.method(globalThis, 'fetch', async (input, options) => {
    const url = new URL(input);
    if (url.hostname === 'oauth2.googleapis.com') {
      assert.equal(options.body.get('grant_type'), 'urn:ietf:params:oauth:grant-type:jwt-bearer');
      assert.equal(options.body.get('assertion').split('.').length, 3);
      return Response.json({ access_token: 'local-oauth-access', expires_in: 3600 });
    }
    if (url.pathname.endsWith('/maypi_claim_proximity_alerts')) {
      assert.equal(options.headers.Authorization, 'Bearer local-service-role');
      return Response.json([{ ...claim, expires_at: new Date(Date.now() + 30000).toISOString() }]);
    }
    if (url.hostname === 'fcm.googleapis.com') {
      assert.equal(options.headers.Authorization, 'Bearer local-oauth-access');
      assert.equal(JSON.parse(options.body).message.fid, claim.installation_id);
      return Response.json({ name: 'test-delivered' });
    }
    assert.ok(url.pathname.endsWith('/maypi_complete_proximity_alert'));
    assert.deepEqual(JSON.parse(options.body), {
      p_alert_id: claim.alert_id,
      p_claim_id: claim.claim_id,
      p_installation_id: claim.installation_id,
      p_outcome: 'sent',
    });
    return new Response(null, { status: 204 });
  });

  globalThis.Deno = {
    env: { get: (name) => environment[name] },
    serve: (handler) => { dispatch = handler; },
  };
  t.after(() => { delete globalThis.Deno; });
  await import('../supabase/functions/maypi-proximity/index.ts');

  const url = 'https://worker.example.invalid';
  const unauthorized = await dispatch(new Request(url, { method: 'POST' }));
  assert.equal(unauthorized.status, 401);
  assert.equal(fetch.mock.callCount(), 0);

  const response = await dispatch(new Request(url, {
    method: 'POST',
    headers: { 'x-maypi-worker-secret': environment.MAYPI_PROXIMITY_WORKER_SECRET },
  }));
  assert.deepEqual(await response.json(), { claimed: 1, sent: 1, recorded: 1 });
  assert.equal(fetch.mock.callCount(), 4);
});
