export const alertTitle = 'El camión recolector está cerca';
export const alertBody = 'Entró en tu zona de aviso. Toca para ver su ubicación.';

const oauthUrl = 'https://oauth2.googleapis.com/token';
const oauthScope = 'https://www.googleapis.com/auth/firebase.messaging';
const encoder = new TextEncoder();

export type ServiceAccount = {
  client_email: string;
  private_key: string;
  project_id: string;
};

export type Claim = {
  alert_id: string;
  claim_id: string;
  route_id: string;
  installation_id: string;
  expires_at: string;
};

export type Delivery = 'sent' | 'retry' | 'invalid_installation' | 'discarded' | 'failed';

function base64Url(value: Uint8Array): string {
  return btoa(String.fromCharCode(...value)).replace(/=+$/, '').replaceAll('+', '-')
    .replaceAll('/', '_');
}

export async function createAccessToken(account: ServiceAccount) {
  const pem = account.private_key.replace(
    /-----BEGIN PRIVATE KEY-----|-----END PRIVATE KEY-----|\s/g,
    '',
  );
  const key = await crypto.subtle.importKey(
    'pkcs8',
    Uint8Array.from(atob(pem), (character) => character.charCodeAt(0)),
    { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' },
    false,
    ['sign'],
  );
  const issued = Math.floor(Date.now() / 1000);
  const header = base64Url(encoder.encode(JSON.stringify({ alg: 'RS256', typ: 'JWT' })));
  const claims = base64Url(encoder.encode(JSON.stringify({
    iss: account.client_email,
    scope: oauthScope,
    aud: oauthUrl,
    iat: issued,
    exp: issued + 3600,
  })));
  const unsigned = header + '.' + claims;
  const signature = await crypto.subtle.sign('RSASSA-PKCS1-v1_5', key, encoder.encode(unsigned));
  const response = await fetch(oauthUrl, {
    method: 'POST',
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion: unsigned + '.' + base64Url(new Uint8Array(signature)),
    }),
    signal: AbortSignal.timeout(8000),
  });
  if (!response.ok) throw new Error('FCM authorization failed: ' + response.status);
  const result = await response.json();
  if (typeof result.access_token !== 'string' || typeof result.expires_in !== 'number') {
    throw new Error('FCM authorization returned an unexpected response');
  }
  return { value: result.access_token as string, expiresAt: Date.now() + result.expires_in * 1000 };
}

export function pushMessage(claim: Claim, now: number) {
  const ttl = Math.min(60, Math.floor((Date.parse(claim.expires_at) - now) / 1000));
  if (!Number.isFinite(ttl) || ttl < 1) return null;
  return {
    message: {
      fid: claim.installation_id,
      notification: { title: alertTitle, body: alertBody },
      android: {
        priority: 'HIGH',
        ttl: ttl + 's',
        notification: {
          channel_id: 'maypi_proximity',
          tag: claim.alert_id,
        },
      },
      data: { kind: 'maypi_proximity', alert_id: claim.alert_id, expires_at: claim.expires_at },
    },
  };
}

export async function sendProximityAlert(
  project: string, accessToken: string, claim: Claim, send = fetch,
): Promise<Delivery> {
  const payload = pushMessage(claim, Date.now());
  if (payload === null) return 'discarded';
  let response: Response;
  try {
    response = await send(
      'https://fcm.googleapis.com/v1/projects/' + encodeURIComponent(project) + '/messages:send',
      {
        method: 'POST',
        headers: { Authorization: 'Bearer ' + accessToken, 'Content-Type': 'application/json' },
        body: JSON.stringify(payload),
        signal: AbortSignal.timeout(8000),
      },
    );
  } catch {
    return 'retry';
  }
  if (response.ok) return 'sent';
  if (response.status === 429 || response.status >= 500 || response.status === 401) return 'retry';

  const failure = await response.json().catch(() => null);
  if (Array.isArray(failure?.error?.details) && failure.error.details.some(
    (detail: { errorCode?: string }) => detail.errorCode === 'UNREGISTERED',
  )) {
    return 'invalid_installation';
  }
  return 'failed';
}
