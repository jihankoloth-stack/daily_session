import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

interface ClaimedDelivery {
  notification_id: string;
  device_id: string;
  attempts: number;
  platform: 'android' | 'ios' | 'web';
  token: string;
  title: string;
  message: string;
}

interface NotificationMeta {
  id: string;
  kind: string | null;
  activity: string | null;
  scheduled_date: string | null;
  session_id: string | null;
  assignment_id: string | null;
  rating_id: string | null;
}

interface ServiceAccount {
  project_id: string;
  client_email: string;
  private_key: string;
}

const CORS_HEADERS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};

function jsonResponse(body: Record<string, unknown>, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      ...CORS_HEADERS,
      'Content-Type': 'application/json',
    },
  });
}

function base64UrlEncodeBytes(bytes: Uint8Array): string {
  let binary = '';
  for (let i = 0; i < bytes.length; i += 1) {
    binary += String.fromCharCode(bytes[i]);
  }
  return btoa(binary).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/g, '');
}

function base64UrlEncodeString(value: string): string {
  return base64UrlEncodeBytes(new TextEncoder().encode(value));
}

function pemToPkcs8Bytes(pem: string): Uint8Array {
  const normalized = pem
    .replace(/\\n/g, '\n')
    .replace(/-----BEGIN PRIVATE KEY-----/g, '')
    .replace(/-----END PRIVATE KEY-----/g, '')
    .replace(/\s+/g, '');
  const binary = atob(normalized);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i += 1) {
    bytes[i] = binary.charCodeAt(i);
  }
  return bytes;
}

async function getFcmAccessToken(sa: ServiceAccount): Promise<string> {
  const nowSec = Math.floor(Date.now() / 1000);
  const header = base64UrlEncodeString(JSON.stringify({ alg: 'RS256', typ: 'JWT' }));
  const payload = base64UrlEncodeString(
    JSON.stringify({
      iss: sa.client_email,
      scope: 'https://www.googleapis.com/auth/firebase.messaging',
      aud: 'https://oauth2.googleapis.com/token',
      iat: nowSec,
      exp: nowSec + 3600,
    }),
  );
  const unsigned = `${header}.${payload}`;
  const keyBytes = pemToPkcs8Bytes(sa.private_key);
  const cryptoKey = await crypto.subtle.importKey(
    'pkcs8',
    keyBytes.buffer,
    { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' },
    false,
    ['sign'],
  );
  const signatureBuffer = await crypto.subtle.sign(
    'RSASSA-PKCS1-v1_5',
    cryptoKey,
    new TextEncoder().encode(unsigned),
  );
  const assertion = `${unsigned}.${base64UrlEncodeBytes(new Uint8Array(signatureBuffer))}`;

  const tokenResp = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion,
    }),
  });

  if (!tokenResp.ok) {
    const errText = await tokenResp.text();
    throw new Error(`OAuth token exchange failed (${tokenResp.status}): ${errText}`);
  }

  const tokenJson = (await tokenResp.json()) as { access_token?: string };
  if (!tokenJson.access_token) {
    throw new Error('OAuth token response missing access_token');
  }
  return tokenJson.access_token;
}

async function authorizeRequest(
  req: Request,
  admin: ReturnType<typeof createClient>,
  supabaseUrl: string,
  anonKey: string,
  jobSecret: string,
): Promise<boolean> {
  const authHeader = req.headers.get('Authorization') ?? '';
  const bearer = authHeader.startsWith('Bearer ') ? authHeader.slice(7).trim() : '';
  if (!bearer) return false;

  if (jobSecret && bearer === jobSecret) {
    return true;
  }

  if (!anonKey) return false;

  const userClient = createClient(supabaseUrl, anonKey, {
    auth: { persistSession: false, autoRefreshToken: false },
    global: { headers: { Authorization: `Bearer ${bearer}` } },
  });
  const { data: userData, error: userErr } = await userClient.auth.getUser(bearer);
  if (userErr || !userData.user) return false;

  const { data: profile, error: profErr } = await admin
    .from('profiles')
    .select('role, status')
    .eq('id', userData.user.id)
    .maybeSingle();

  if (profErr || !profile) return false;
  return (
    profile.status === 'active' &&
    (profile.role === 'admin' || profile.role === 'advisor')
  );
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: CORS_HEADERS });
  }
  if (req.method !== 'POST') {
    return jsonResponse({ error: 'Method not allowed' }, 405);
  }

  const supabaseUrl = Deno.env.get('SUPABASE_URL') ?? '';
  const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '';
  const anonKey =
    Deno.env.get('SUPABASE_ANON_KEY') ?? Deno.env.get('SUPABASE_PUBLISHABLE_KEY') ?? '';
  const jobSecret = Deno.env.get('MORNING_PUSH_JOB_SECRET') ?? '';
  const saRaw = Deno.env.get('FIREBASE_SERVICE_ACCOUNT_JSON') ?? '';
  const gatewayUrl = Deno.env.get('MORNING_PUSH_GATEWAY_URL') ?? '';
  const gatewaySecret = Deno.env.get('MORNING_PUSH_GATEWAY_SECRET') ?? '';

  if (!supabaseUrl || !serviceKey) {
    return jsonResponse({ error: 'Supabase environment not configured' }, 500);
  }

  const admin = createClient(supabaseUrl, serviceKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  const authorized = await authorizeRequest(req, admin, supabaseUrl, anonKey, jobSecret);
  if (!authorized) {
    return jsonResponse({ error: 'Unauthorized' }, 401);
  }

  let serviceAccount: ServiceAccount | null = null;
  if (saRaw) {
    try {
      const parsed = JSON.parse(saRaw) as Partial<ServiceAccount>;
      if (parsed.project_id && parsed.client_email && parsed.private_key) {
        serviceAccount = {
          project_id: parsed.project_id,
          client_email: parsed.client_email,
          private_key: parsed.private_key,
        };
      }
    } catch {
      return jsonResponse({ error: 'Invalid FIREBASE_SERVICE_ACCOUNT_JSON' }, 500);
    }
  }

  if (!serviceAccount && (!gatewayUrl || !gatewaySecret)) {
    return jsonResponse({
      claimed: 0,
      delivered: 0,
      failed: 0,
      skipped: true,
      reason: 'FIREBASE_SERVICE_ACCOUNT_JSON is not configured yet',
    });
  }

  const { data: claimedRows, error: claimError } = await admin.rpc('morning_claim_push');
  if (claimError) {
    return jsonResponse({ error: claimError.message }, 500);
  }

  const rows = (claimedRows ?? []) as ClaimedDelivery[];
  if (rows.length === 0) {
    return jsonResponse({ claimed: 0, delivered: 0, failed: 0 });
  }

  const notifIds = [...new Set(rows.map((r) => r.notification_id))];
  const { data: metaRows } = await admin
    .from('morning_notifications')
    .select('id, kind, activity, scheduled_date, session_id, assignment_id, rating_id')
    .in('id', notifIds);

  const metaById = new Map<string, NotificationMeta>();
  for (const m of (metaRows ?? []) as NotificationMeta[]) {
    metaById.set(m.id, m);
  }

  let fcmAccessToken = '';
  if (serviceAccount) {
    fcmAccessToken = await getFcmAccessToken(serviceAccount);
  }

  let delivered = 0;
  let failed = 0;

  for (const item of rows) {
    const meta = metaById.get(item.notification_id);
    try {
      if (serviceAccount) {
        const fcmEndpoint = `https://fcm.googleapis.com/v1/projects/${serviceAccount.project_id}/messages:send`;
        const dataPayload: Record<string, string> = {
          route: '/morning',
          notification_id: item.notification_id,
          kind: meta?.kind ?? 'assignment',
          scheduled_date: meta?.scheduled_date ?? '',
          activity: meta?.activity ?? '',
          session_id: meta?.session_id ?? '',
          assignment_id: meta?.assignment_id ?? '',
          rating_id: meta?.rating_id ?? '',
        };

        const response = await fetch(fcmEndpoint, {
          method: 'POST',
          headers: {
            'Content-Type': 'application/json',
            Authorization: `Bearer ${fcmAccessToken}`,
          },
          body: JSON.stringify({
            message: {
              token: item.token,
              notification: {
                title: item.title,
                body: item.message,
              },
              data: dataPayload,
              android: {
                priority: 'HIGH',
                notification: {
                  channel_id: 'daily_session_reminders',
                  sound: 'default',
                },
              },
              apns: {
                headers: { 'apns-priority': '10' },
                payload: {
                  aps: { sound: 'default' },
                },
              },
            },
          }),
        });

        if (response.ok) {
          delivered += 1;
          await admin
            .from('morning_push_deliveries')
            .update({
              delivered_at: new Date().toISOString(),
              last_error: null,
              updated_at: new Date().toISOString(),
            })
            .eq('notification_id', item.notification_id)
            .eq('device_id', item.device_id);
          continue;
        }

        const errBody = await response.text();
        const isUnregistered =
          response.status === 404 ||
          response.status === 410 ||
          errBody.includes('UNREGISTERED');
        const isTerminal =
          isUnregistered ||
          response.status === 400 ||
          errBody.includes('INVALID_ARGUMENT');

        failed += 1;
        await admin
          .from('morning_push_deliveries')
          .update({
            terminal: isTerminal || item.attempts >= 8,
            last_error: `FCM HTTP ${response.status}: ${errBody.slice(0, 300)}`,
            updated_at: new Date().toISOString(),
          })
          .eq('notification_id', item.notification_id)
          .eq('device_id', item.device_id);

        if (isUnregistered) {
          await admin
            .from('morning_push_devices')
            .delete()
            .eq('id', item.device_id);
        }
      } else {
        const response = await fetch(gatewayUrl, {
          method: 'POST',
          headers: {
            'Content-Type': 'application/json',
            Authorization: `Bearer ${gatewaySecret}`,
          },
          body: JSON.stringify({
            platform: item.platform,
            token: item.token,
            title: item.title,
            body: item.message,
            data: {
              route: '/morning',
              notification_id: item.notification_id,
              kind: meta?.kind ?? 'assignment',
              scheduled_date: meta?.scheduled_date ?? '',
              activity: meta?.activity ?? '',
              rating_id: meta?.rating_id ?? '',
            },
          }),
        });

        if (response.ok) {
          delivered += 1;
          await admin
            .from('morning_push_deliveries')
            .update({
              delivered_at: new Date().toISOString(),
              last_error: null,
              updated_at: new Date().toISOString(),
            })
            .eq('notification_id', item.notification_id)
            .eq('device_id', item.device_id);
        } else {
          failed += 1;
          const errText = await response.text();
          await admin
            .from('morning_push_deliveries')
            .update({
              terminal: response.status === 404 || response.status === 410 || item.attempts >= 8,
              last_error: `Gateway HTTP ${response.status}: ${errText.slice(0, 300)}`,
              updated_at: new Date().toISOString(),
            })
            .eq('notification_id', item.notification_id)
            .eq('device_id', item.device_id);
        }
      }
    } catch (error) {
      failed += 1;
      const errMsg = error instanceof Error ? error.message : String(error);
      await admin
        .from('morning_push_deliveries')
        .update({
          terminal: item.attempts >= 8,
          last_error: errMsg.slice(0, 300),
          updated_at: new Date().toISOString(),
        })
        .eq('notification_id', item.notification_id)
        .eq('device_id', item.device_id);
    }
  }

  return jsonResponse({ claimed: rows.length, delivered, failed });
});
