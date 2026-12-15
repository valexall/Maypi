import { createAccessToken, sendProximityAlert } from './fcm.ts';
import type { Claim, ServiceAccount } from './fcm.ts';

let accessToken: Awaited<ReturnType<typeof createAccessToken>> | undefined;

function environment(name: string): string {
  const value = Deno.env.get(name);
  if (!value) throw new Error('Missing environment variable: ' + name);
  return value;
}

async function matchesSecret(actual: string, expected: string): Promise<boolean> {
  const encoder = new TextEncoder();
  const digest = async (value: string) =>
    new Uint8Array(await crypto.subtle.digest('SHA-256', encoder.encode(value)));
  const [left, right] = await Promise.all([digest(actual), digest(expected)]);
  let mismatch = 0;
  for (let index = 0; index < left.length; index++) mismatch |= left[index] ^ right[index];
  return mismatch === 0;
}

async function rpc<T>(name: string, body: Record<string, unknown>): Promise<T> {
  const key = environment('SUPABASE_SERVICE_ROLE_KEY');
  const response = await fetch(environment('SUPABASE_URL') + '/rest/v1/rpc/' + name, {
    method: 'POST',
    headers: {
      apikey: key,
      Authorization: 'Bearer ' + key,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify(body),
    signal: AbortSignal.timeout(8000),
  });
  if (!response.ok) throw new Error('Database RPC failed: ' + name + ' ' + response.status);
  const payload = await response.text();
  return (payload ? JSON.parse(payload) : undefined) as T;
}

Deno.serve(async (request) => {
  if (request.method !== 'POST') return new Response(null, { status: 405 });
  try {
    const secret = request.headers.get('x-maypi-worker-secret');
    if (!secret || !await matchesSecret(secret, environment('MAYPI_PROXIMITY_WORKER_SECRET'))) {
      return new Response(null, { status: 401 });
    }

    const account = JSON.parse(environment('MAYPI_FCM_SERVICE_ACCOUNT')) as ServiceAccount;
    if (!accessToken || accessToken.expiresAt <= Date.now() + 60000) {
      accessToken = await createAccessToken(account);
    }
    const token = accessToken.value;
    const claims = await rpc<Claim[]>('maypi_claim_proximity_alerts', { p_limit: 25 });
    const deliveries = await Promise.allSettled(claims.map(async (claim) => {
      const outcome = await sendProximityAlert(account.project_id, token, claim);
      await rpc('maypi_complete_proximity_alert', {
        p_alert_id: claim.alert_id,
        p_claim_id: claim.claim_id,
        p_installation_id: claim.installation_id,
        p_outcome: outcome,
      });
      if (outcome === 'retry' && accessToken?.value === token) accessToken = undefined;
      return outcome;
    }));
    const recorded = deliveries.filter((delivery) => delivery.status === 'fulfilled');
    const sent = recorded.filter((delivery) => delivery.value === 'sent').length;
    if (recorded.length !== deliveries.length) {
      console.error('Proximity alerts could not all be recorded');
    }
    if (recorded.some((delivery) => delivery.value === 'failed')) {
      console.error('FCM rejected a proximity alert permanently');
    }
    return Response.json({ claimed: claims.length, sent, recorded: recorded.length });
  } catch {
    console.error('Proximity dispatch could not run');
    return new Response(null, { status: 503 });
  }
});
