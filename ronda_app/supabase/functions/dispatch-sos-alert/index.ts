// Supabase Edge Function: dispatch-sos-alert
// Dispatches high-priority FCM HTTP v1 notifications for SOS alerts, escalations,
// and responder/reporter status transitions.

import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

interface FirebaseServiceAccount {
  client_email: string;
  private_key: string;
  project_id?: string;
  token_uri?: string;
}

interface DispatchRequestBody {
  sos_id?: string;
  is_escalation?: boolean;
}

interface DeviceTokenRow {
  fcm_token: string;
  platform: 'android' | 'ios';
}

interface SiteMembershipRow {
  user_id: string;
}

interface SosEventRow {
  id: string;
  site_id: string;
  reporter_id: string;
  responder_id: string | null;
  category: string;
  tier: string | null;
  broadcast_radius_m: number | null;
  broadcast_to_residents_at: string | null;
  escalated_at: string | null;
  latitude: number;
  longitude: number;
  address_note: string | null;
  note: string | null;
  status: string;
  resolution_note: string | null;
  cancel_reason: string | null;
  sites: { name?: string } | null;
  profiles: { full_name?: string } | null;
}

type SosStatus =
  | 'open'
  | 'acknowledged'
  | 'on_scene'
  | 'resolved'
  | 'cancelled_false_alarm';

const VALID_SOS_STATUSES = new Set<SosStatus>([
  'open',
  'acknowledged',
  'on_scene',
  'resolved',
  'cancelled_false_alarm',
]);

const CORS_HEADERS: Record<string, string> = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};

const SOS_ANDROID_CHANNEL_ID = 'rondadigital_sos_alarm_v2';

const CATEGORY_LABELS: Record<string, string> = {
  pencurian: 'Pencurian',
  kebakaran: 'Kebakaran',
  medis: 'Darurat Medis',
  orang_mencurigakan: 'Orang Mencurigakan',
  darurat: 'Darurat Umum',
};

function jsonResponse(body: Record<string, unknown>, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      ...CORS_HEADERS,
      'Content-Type': 'application/json',
    },
  });
}

function base64UrlEncode(input: Uint8Array): string {
  let binary = '';
  for (let i = 0; i < input.length; i++) {
    binary += String.fromCharCode(input[i]);
  }
  return btoa(binary).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/g, '');
}

function pemToArrayBuffer(pem: string): ArrayBuffer {
  const cleaned = pem
    .replace(/-----BEGIN PRIVATE KEY-----/g, '')
    .replace(/-----END PRIVATE KEY-----/g, '')
    .replace(/\s+/g, '');
  const binary = atob(cleaned);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) {
    bytes[i] = binary.charCodeAt(i);
  }
  return bytes.buffer;
}

async function getFirebaseAccessToken(account: FirebaseServiceAccount): Promise<string> {
  const nowSec = Math.floor(Date.now() / 1000);
  const tokenUri = account.token_uri ?? 'https://oauth2.googleapis.com/token';

  const header = base64UrlEncode(
    new TextEncoder().encode(JSON.stringify({ alg: 'RS256', typ: 'JWT' })),
  );
  const claimSet = base64UrlEncode(
    new TextEncoder().encode(
      JSON.stringify({
        iss: account.client_email,
        scope: 'https://www.googleapis.com/auth/firebase.messaging',
        aud: tokenUri,
        iat: nowSec,
        exp: nowSec + 3600,
      }),
    ),
  );

  const signingInput = `${header}.${claimSet}`;
  const key = await crypto.subtle.importKey(
    'pkcs8',
    pemToArrayBuffer(account.private_key),
    { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' },
    false,
    ['sign'],
  );
  const signatureBuffer = await crypto.subtle.sign(
    'RSASSA-PKCS1-v1_5',
    key,
    new TextEncoder().encode(signingInput),
  );
  const jwt = `${signingInput}.${base64UrlEncode(new Uint8Array(signatureBuffer))}`;

  const tokenResp = await fetch(tokenUri, {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion: jwt,
    }),
  });

  if (!tokenResp.ok) {
    const errText = await tokenResp.text();
    throw new Error(`FCM OAuth token exchange failed (${tokenResp.status}): ${errText}`);
  }

  const tokenData = (await tokenResp.json()) as { access_token?: string };
  if (!tokenData.access_token) {
    throw new Error('FCM OAuth response missing access_token.');
  }
  return tokenData.access_token;
}

async function sendFcmMessage(params: {
  projectId: string;
  accessToken: string;
  deviceToken: string;
  title: string;
  body: string;
  data: Record<string, string>;
}): Promise<{ ok: boolean; unregistered: boolean; error?: string }> {
  const endpoint = `https://fcm.googleapis.com/v1/projects/${params.projectId}/messages:send`;
  const resp = await fetch(endpoint, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${params.accessToken}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      message: {
        token: params.deviceToken,
        notification: {
          title: params.title,
          body: params.body,
        },
        data: params.data,
        android: {
          priority: 'high',
          ttl: '120s',
          notification: {
            channel_id: SOS_ANDROID_CHANNEL_ID,
            sound: 'sos_alarm',
            notification_priority: 'PRIORITY_MAX',
            visibility: 'PUBLIC',
            default_vibrate_timings: false,
            vibrate_timings: ['0s', '0.5s', '0.2s', '0.5s', '0.2s', '0.5s'],
          },
        },
        apns: {
          headers: {
            'apns-priority': '10',
            'apns-push-type': 'alert',
          },
          payload: {
            aps: {
              sound: 'default',
              'interruption-level': 'time-sensitive',
            },
          },
        },
      },
    }),
  });

  if (resp.ok) {
    return { ok: true, unregistered: false };
  }

  const rawError = await resp.text();
  const unregistered =
    resp.status === 404 ||
    rawError.includes('UNREGISTERED') ||
    rawError.includes('registration-token-not-registered');
  return { ok: false, unregistered, error: rawError };
}

Deno.serve(async (req: Request): Promise<Response> => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: CORS_HEADERS });
  }
  if (req.method !== 'POST') {
    return jsonResponse({ error: 'Method not allowed.' }, 405);
  }

  const supabaseUrl = Deno.env.get('SUPABASE_URL');
  const supabaseAnonKey = Deno.env.get('SUPABASE_ANON_KEY');
  const serviceRoleKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  const firebaseServiceAccountRaw = Deno.env.get('FIREBASE_SERVICE_ACCOUNT_JSON');
  const firebaseProjectIdEnv = Deno.env.get('FIREBASE_PROJECT_ID');

  if (!supabaseUrl || !supabaseAnonKey || !serviceRoleKey) {
    return jsonResponse({ error: 'Supabase environment variables are incomplete.' }, 500);
  }
  if (!firebaseServiceAccountRaw) {
    return jsonResponse(
      { error: 'FIREBASE_SERVICE_ACCOUNT_JSON secret is not configured.' },
      500,
    );
  }

  let body: DispatchRequestBody;
  try {
    body = (await req.json()) as DispatchRequestBody;
  } catch {
    return jsonResponse({ error: 'Invalid JSON request body.' }, 400);
  }

  const sosId = body.sos_id?.trim();
  const isEscalation = body.is_escalation === true;
  if (!sosId) {
    return jsonResponse({ error: 'sos_id is required.' }, 400);
  }

  const authHeader = req.headers.get('Authorization') ?? '';
  const bearerToken = authHeader.replace(/^Bearer\s+/i, '').trim();
  if (!bearerToken) {
    return jsonResponse({ error: 'Missing Authorization header.' }, 401);
  }

  const adminClient = createClient(supabaseUrl, serviceRoleKey);
  const isServiceCall = bearerToken === serviceRoleKey;

  let callerUserId: string | null = null;
  if (!isServiceCall) {
    const userClient = createClient(supabaseUrl, supabaseAnonKey, {
      global: { headers: { Authorization: `Bearer ${bearerToken}` } },
    });
    const { data: userData, error: userErr } = await userClient.auth.getUser();
    if (userErr || !userData.user) {
      return jsonResponse({ error: 'Invalid authentication token.' }, 401);
    }
    callerUserId = userData.user.id;
  }

  const { data: sosEventRaw, error: sosError } = await adminClient
    .from('sos_events')
    .select(
      'id, site_id, reporter_id, responder_id, category, tier, broadcast_radius_m, broadcast_to_residents_at, escalated_at, latitude, longitude, address_note, note, status, resolution_note, cancel_reason, sites(name), profiles!sos_events_reporter_id_fkey(full_name)',
    )
    .eq('id', sosId)
    .maybeSingle();

  if (sosError || !sosEventRaw) {
    return jsonResponse({ error: 'SOS event not found.' }, 404);
  }

  const sosEvent = sosEventRaw as unknown as SosEventRow;
  if (!VALID_SOS_STATUSES.has(sosEvent.status as SosStatus)) {
    return jsonResponse({ error: 'Unsupported SOS status.' }, 400);
  }
  const sosStatus = sosEvent.status as SosStatus;

  // Authorize non-service callers: the authenticated reporter (including nearby SOS) or active site staff.
  let isCallerStaff = false;
  if (!isServiceCall && callerUserId !== null) {
    const { data: callerMembership } = await adminClient
      .from('site_memberships')
      .select('role, status')
      .eq('site_id', sosEvent.site_id)
      .eq('user_id', callerUserId)
      .eq('status', 'active')
      .maybeSingle();

    isCallerStaff =
      callerMembership !== null &&
      (callerMembership.role === 'admin' || callerMembership.role === 'officer');

    const isReporter = sosEvent.reporter_id === callerUserId;
    if (!isReporter && !isCallerStaff) {
      return jsonResponse({ error: 'Forbidden for this site.' }, 403);
    }
    if (isEscalation && !isCallerStaff) {
      return jsonResponse({ error: 'Only site staff or escalation cron can trigger SOS escalation.' }, 403);
    }
  }

  if (
    isEscalation &&
    (sosStatus === 'resolved' || sosStatus === 'cancelled_false_alarm')
  ) {
    return jsonResponse({ error: 'Cannot escalate a closed SOS event.' }, 409);
  }

  const tier: 'regu' | 'massal' = sosEvent.tier === 'massal' ? 'massal' : 'regu';
  const broadcastRadiusM =
    typeof sosEvent.broadcast_radius_m === 'number' && Number.isFinite(sosEvent.broadcast_radius_m)
      ? sosEvent.broadcast_radius_m
      : 200;

  let includeResidents = false;
  if (isEscalation) {
    includeResidents = true;
  } else if (sosStatus === 'open') {
    includeResidents = tier === 'massal' || Boolean(sosEvent.broadcast_to_residents_at);
  } else {
    includeResidents = Boolean(sosEvent.broadcast_to_residents_at);
  }

  if (
    (isEscalation || sosStatus === 'open') &&
    includeResidents &&
    !sosEvent.broadcast_to_residents_at
  ) {
    await adminClient
      .from('sos_events')
      .update({ broadcast_to_residents_at: new Date().toISOString() })
      .eq('id', sosId)
      .is('broadcast_to_residents_at', null);
  }

  const targetRoles = includeResidents
    ? ['officer', 'admin', 'resident']
    : ['officer', 'admin'];

  const { data: targetMembers, error: memberError } = await adminClient
    .from('site_memberships')
    .select('user_id')
    .eq('site_id', sosEvent.site_id)
    .eq('status', 'active')
    .in('role', targetRoles);

  if (memberError) {
    return jsonResponse({ error: 'Failed to load site target memberships.' }, 500);
  }

  const recipientSet = new Set<string>(
    ((targetMembers ?? []) as SiteMembershipRow[]).map((m) => m.user_id),
  );

  if (isEscalation) {
    if (callerUserId) {
      recipientSet.delete(callerUserId);
    }
  } else if (sosStatus === 'open') {
    // Exclude the SOS reporter so the caller's own phone does not blast a self-alarm.
    recipientSet.delete(sosEvent.reporter_id);
    if (callerUserId) {
      recipientSet.delete(callerUserId);
    }
  } else {
    // Include the reporter (even for regu or nearby SOS) and exclude whoever triggered the update.
    recipientSet.add(sosEvent.reporter_id);
    if (callerUserId) {
      recipientSet.delete(callerUserId);
    }
  }

  const targetUserIds = Array.from(recipientSet);
  if (targetUserIds.length === 0) {
    return jsonResponse({
      ok: true,
      sos_id: sosId,
      status: sosStatus,
      tier,
      broadcast_to_residents: includeResidents,
      broadcast_radius_m: broadcastRadiusM,
      targeted_tokens: 0,
      delivered: 0,
      failed: 0,
      pruned_tokens: 0,
    });
  }

  const { data: tokensData, error: tokensError } = await adminClient
    .from('device_tokens')
    .select('fcm_token, platform')
    .in('user_id', targetUserIds);

  if (tokensError) {
    return jsonResponse({ error: 'Failed to load target device tokens.' }, 500);
  }

  const deviceTokens = (tokensData ?? []) as DeviceTokenRow[];
  if (deviceTokens.length === 0) {
    return jsonResponse({
      ok: true,
      sos_id: sosId,
      status: sosStatus,
      tier,
      broadcast_to_residents: includeResidents,
      broadcast_radius_m: broadcastRadiusM,
      targeted_tokens: 0,
      delivered: 0,
      failed: 0,
      pruned_tokens: 0,
    });
  }

  let responderName = 'Petugas Jaga';
  if (sosEvent.responder_id) {
    const { data: responderProfile } = await adminClient
      .from('profiles')
      .select('full_name')
      .eq('id', sosEvent.responder_id)
      .maybeSingle();
    const trimmedResponder = (responderProfile as { full_name?: string } | null)?.full_name?.trim();
    if (trimmedResponder) {
      responderName = trimmedResponder;
    }
  }

  let serviceAccount: FirebaseServiceAccount;
  try {
    serviceAccount = JSON.parse(firebaseServiceAccountRaw) as FirebaseServiceAccount;
  } catch {
    return jsonResponse({ error: 'Invalid FIREBASE_SERVICE_ACCOUNT_JSON format.' }, 500);
  }

  const projectId = firebaseProjectIdEnv || serviceAccount.project_id;
  if (!projectId) {
    return jsonResponse({ error: 'FIREBASE_PROJECT_ID is not configured.' }, 500);
  }

  let accessToken: string;
  try {
    accessToken = await getFirebaseAccessToken(serviceAccount);
  } catch (err) {
    return jsonResponse(
      { error: err instanceof Error ? err.message : 'Failed to authenticate with FCM.' },
      502,
    );
  }

  const siteName = sosEvent.sites?.name?.trim() || 'Wilayah Patroli';
  const reporterName = sosEvent.profiles?.full_name?.trim() || 'Warga';
  const categoryLabel = CATEGORY_LABELS[sosEvent.category] ?? 'Darurat';
  const trimmedAddress = sosEvent.address_note?.trim() ?? '';
  const locationHint = trimmedAddress ? ` (${trimmedAddress})` : '';
  const resolutionNote = sosEvent.resolution_note?.trim() ?? '';
  const cancelReason = sosEvent.cancel_reason?.trim() ?? '';

  let title: string;
  let bodyText: string;

  if (isEscalation) {
    title = `ESKALASI SOS: ${categoryLabel}`;
    bodyText = `Belum ditanggapi! ${reporterName}${locationHint} di ${siteName} butuh bantuan segera (siaran radius ${broadcastRadiusM}m).`;
  } else if (sosStatus === 'open') {
    title = includeResidents
      ? `DARURAT MASSAL: ${categoryLabel}`
      : `DARURAT SOS: ${categoryLabel}`;
    bodyText = includeResidents
      ? `${reporterName}${locationHint} di ${siteName} memicu alarm SOS darurat massal (radius ${broadcastRadiusM}m).`
      : `${reporterName}${locationHint} di ${siteName} memicu alarm SOS regu jaga.`;
  } else if (sosStatus === 'acknowledged') {
    title = 'SOS Ditanggapi Petugas';
    bodyText = `${responderName} sedang menuju lokasi darurat ${categoryLabel} dari ${reporterName}${locationHint} di ${siteName}.`;
  } else if (sosStatus === 'on_scene') {
    title = 'Petugas Tiba di Lokasi SOS';
    bodyText = `${responderName} sudah tiba di lokasi darurat ${categoryLabel} dari ${reporterName}${locationHint} di ${siteName}.`;
  } else if (sosStatus === 'resolved') {
    title = 'Darurat SOS Selesai Ditangani';
    bodyText = resolutionNote
      ? `Penanganan darurat ${categoryLabel} oleh ${responderName} di lokasi ${reporterName}${locationHint} (${siteName}) dinyatakan selesai. Catatan: ${resolutionNote}`
      : `Penanganan darurat ${categoryLabel} oleh ${responderName} di lokasi ${reporterName}${locationHint} (${siteName}) dinyatakan selesai.`;
  } else {
    title = 'Panggilan SOS Dibatalkan';
    bodyText = cancelReason
      ? `Panggilan darurat ${categoryLabel} dari ${reporterName}${locationHint} di ${siteName} telah dibatalkan. Alasan: ${cancelReason}`
      : `Panggilan darurat ${categoryLabel} dari ${reporterName}${locationHint} di ${siteName} telah dibatalkan.`;
  }

  const effectiveEscalated = isEscalation || Boolean(sosEvent.escalated_at);
  const fcmData: Record<string, string> = {
    type: 'sos',
    sos_id: String(sosEvent.id),
    site_id: String(sosEvent.site_id),
    category: String(sosEvent.category),
    tier,
    broadcast_radius_m: String(broadcastRadiusM),
    broadcast_to_residents: includeResidents ? 'true' : 'false',
    status: sosStatus,
    is_escalation: effectiveEscalated ? 'true' : 'false',
    reporter_name: reporterName,
    responder_name: sosEvent.responder_id ? responderName : '',
    latitude: String(sosEvent.latitude),
    longitude: String(sosEvent.longitude),
  };

  let delivered = 0;
  let failed = 0;
  const staleTokens: string[] = [];

  await Promise.all(
    deviceTokens.map(async (row) => {
      const outcome = await sendFcmMessage({
        projectId,
        accessToken,
        deviceToken: row.fcm_token,
        title,
        body: bodyText,
        data: fcmData,
      });
      if (outcome.ok) {
        delivered++;
      } else {
        failed++;
        if (outcome.unregistered) {
          staleTokens.push(row.fcm_token);
        }
      }
    }),
  );

  if (staleTokens.length > 0) {
    await adminClient.from('device_tokens').delete().in('fcm_token', staleTokens);
  }

  return jsonResponse({
    ok: true,
    sos_id: sosId,
    status: sosStatus,
    tier,
    broadcast_to_residents: includeResidents,
    broadcast_radius_m: broadcastRadiusM,
    targeted_tokens: deviceTokens.length,
    delivered,
    failed,
    pruned_tokens: staleTokens.length,
  });
});
