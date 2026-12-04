// Supabase Edge Function: escalate-stale-sos
// Scheduled every 1 minute to escalate unacknowledged SOS events past site SLA.

import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

interface OpenSosRow {
  id: string;
  site_id: string;
  triggered_at: string;
  broadcast_to_residents_at: string | null;
  sites: {
    sos_escalation_minutes: number;
  } | null;
}

const CORS_HEADERS: Record<string, string> = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type, x-cron-secret',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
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

Deno.serve(async (req: Request): Promise<Response> => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: CORS_HEADERS });
  }
  if (req.method !== 'POST') {
    return jsonResponse({ error: 'Method not allowed.' }, 405);
  }

  const supabaseUrl = Deno.env.get('SUPABASE_URL');
  const serviceRoleKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  const cronSecret = Deno.env.get('CRON_SECRET');

  if (!supabaseUrl || !serviceRoleKey) {
    return jsonResponse({ error: 'Supabase environment variables are incomplete.' }, 500);
  }

  const authHeader = req.headers.get('Authorization') ?? '';
  const bearerToken = authHeader.replace(/^Bearer\s+/i, '').trim();
  const providedCronSecret = req.headers.get('x-cron-secret')?.trim() ?? '';

  const authorizedByServiceRole = bearerToken === serviceRoleKey;
  const authorizedByCronSecret = Boolean(cronSecret) && providedCronSecret === cronSecret;
  if (!authorizedByServiceRole && !authorizedByCronSecret) {
    return jsonResponse({ error: 'Unauthorized escalation trigger.' }, 401);
  }

  const adminClient = createClient(supabaseUrl, serviceRoleKey);
  const { data: openEvents, error: queryError } = await adminClient
    .from('sos_events')
    .select(
      'id, site_id, triggered_at, broadcast_to_residents_at, sites!inner(sos_escalation_minutes)',
    )
    .eq('status', 'open')
    .is('escalated_at', null);

  if (queryError) {
    return jsonResponse({ error: 'Failed to query open SOS events.' }, 500);
  }

  const candidates = (openEvents ?? []) as unknown as OpenSosRow[];
  const nowMs = Date.now();
  const nowIso = new Date(nowMs).toISOString();

  let escalatedCount = 0;
  let dispatchSucceeded = 0;
  let dispatchFailed = 0;

  for (const row of candidates) {
    const slaMinutes = row.sites?.sos_escalation_minutes ?? 3;
    const triggeredMs = Date.parse(row.triggered_at);
    if (!Number.isFinite(triggeredMs)) {
      continue;
    }

    const deadlineMs = triggeredMs + slaMinutes * 60_000;
    if (nowMs < deadlineMs) {
      continue;
    }

    // Optimistic guard prevents double-escalation across concurrent cron triggers.
    const escalationUpdates: Record<string, string> = {
      escalated_at: nowIso,
    };
    if (!row.broadcast_to_residents_at) {
      escalationUpdates.broadcast_to_residents_at = nowIso;
    }

    const { data: claimed, error: updateError } = await adminClient
      .from('sos_events')
      .update(escalationUpdates)
      .eq('id', row.id)
      .eq('status', 'open')
      .is('escalated_at', null)
      .select('id')
      .maybeSingle();

    if (updateError || !claimed) {
      continue;
    }

    escalatedCount++;

    try {
      const dispatchResp = await fetch(`${supabaseUrl}/functions/v1/dispatch-sos-alert`, {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${serviceRoleKey}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({
          sos_id: row.id,
          is_escalation: true,
        }),
      });
      if (dispatchResp.ok) {
        dispatchSucceeded++;
      } else {
        dispatchFailed++;
      }
    } catch {
      dispatchFailed++;
    }
  }

  return jsonResponse({
    ok: true,
    checked: candidates.length,
    escalated: escalatedCount,
    dispatch_succeeded: dispatchSucceeded,
    dispatch_failed: dispatchFailed,
  });
});
