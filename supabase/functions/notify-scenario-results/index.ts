import { serve } from "https://deno.land/std@0.168.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type"
};

serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    const supabaseUrl = Deno.env.get("SUPABASE_URL");
    const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");

    if (!supabaseUrl || !serviceKey) {
      console.error("[notify-scenario-results] Missing SUPABASE_URL or SERVICE_ROLE_KEY");
      return json({ error: "Missing Supabase configuration" }, 500);
    }

    const db = createClient(supabaseUrl, serviceKey);

    // 1) Find expired scenarios that haven't been notified yet
    const nowIso = new Date().toISOString();
    const { data: scenarios, error: scenariosErr } = await db
      .from("scenarios")
      .select("id, title, expires_at, is_active, results_notified_at")
      .lte("expires_at", nowIso)
      .eq("is_active", true)
      .is("results_notified_at", null)
      .limit(20);

    if (scenariosErr) {
      console.error("[notify-scenario-results] scenarios query error:", scenariosErr);
      return json({ error: "Failed to query scenarios" }, 500);
    }

    if (!scenarios || scenarios.length === 0) {
      console.log("[notify-scenario-results] No scenarios to notify");
      return json({ message: "Nothing to do" }, 200);
    }

    console.log(`[notify-scenario-results] Found ${scenarios.length} scenario(s) to notify`);

    let totalUsers = 0;
    let totalSent = 0;
    const apnsAvailable = hasAPNsConfig();

    for (const sc of scenarios) {
      const scenarioId = sc.id as string;
      const scenarioTitle = sc.title as string;

      // 2) Find participant users: submissions ∪ votes
      const [subsRes, votesRes] = await Promise.all([
        db.from("scenario_submissions").select("user_id").eq("scenario_id", scenarioId),
        db.from("scenario_votes").select("user_id").eq("scenario_id", scenarioId)
      ]);

      if (subsRes.error) {
        console.error("[notify-scenario-results] submissions query error:", subsRes.error);
        continue;
      }
      if (votesRes.error) {
        console.error("[notify-scenario-results] votes query error:", votesRes.error);
        continue;
      }

      const submitterIds = (subsRes.data ?? []).map((r: any) => r.user_id);
      const voterIds = (votesRes.data ?? []).map((r: any) => r.user_id);
      const uniqueUserIds = Array.from(new Set([...submitterIds, ...voterIds]));

      console.log(`[notify-scenario-results] scenario=${scenarioId} participants=${uniqueUserIds.length}`);
      totalUsers += uniqueUserIds.length;

      // 3) For each user: insert DB notification and send push
      const sentForScenario = await notifyUsersForScenario(db, uniqueUserIds, scenarioId, scenarioTitle, apnsAvailable);
      totalSent += sentForScenario;

      // 4) Mark scenario as notified to ensure idempotency
      const { error: updateErr } = await db
        .from("scenarios")
        .update({ results_notified_at: new Date().toISOString() })
        .eq("id", scenarioId);

      if (updateErr) {
        console.error("[notify-scenario-results] Failed to set results_notified_at:", updateErr);
      } else {
        console.log(`[notify-scenario-results] Marked scenario=${scenarioId} notified`);
      }
    }

    return json({
      message: "Completed results notifications",
      scenariosProcessed: scenarios.length,
      participants: totalUsers,
      pushesAttempted: totalSent,
      apnsAvailable
    }, 200);

  } catch (err: any) {
    console.error("[notify-scenario-results] Unhandled error:", err?.message || err);
    return json({ error: "Internal server error", details: String(err?.message || err) }, 500);
  }
});

function json(body: Record<string, unknown>, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" }
  });
}

/**
 * Insert DB notification and send push for each user.
 * Uses APNs when configured; otherwise just inserts DB notifications.
 */
async function notifyUsersForScenario(
  db: ReturnType<typeof createClient>,
  userIds: string[],
  scenarioId: string,
  scenarioTitle: string,
  apnsAvailable: boolean
): Promise<number> {
  let pushCount = 0;
  const title = "Scenario ended";
  const body = "Results are posted.";
  const type = "scenario_results";

  // Preload all device tokens for all users
  const { data: tokens, error: tokenErr } = await db
    .from("user_device_tokens")
    .select("user_id, device_token")
    .in("user_id", userIds);

  if (tokenErr) {
    console.error("[notify-scenario-results] tokens query error:", tokenErr);
  }

  // Map user -> device tokens
  const tokenMap = new Map<string, string[]>();
  for (const row of tokens ?? []) {
    tokenMap.set(row.user_id, [...(tokenMap.get(row.user_id) ?? []), row.device_token]);
  }

  for (const userId of userIds) {
    try {
      // Insert DB notification (actor/system left empty)
      await createDatabaseNotification(db, {
        user_id: userId,
        type,
        title,
        message: body,
        content_id: scenarioId,
        content_type: "scenario",
        content_title: scenarioTitle
      });

      // Send push (if APNs configured)
      const devices = tokenMap.get(userId) ?? [];
      if (apnsAvailable && devices.length > 0) {
        for (const deviceToken of devices) {
          const payload = buildNotificationPayload({
            title, body, type,
            data: { scenario_id: scenarioId, scenario_title: scenarioTitle }
          });
          const result = await sendViaAPNs(deviceToken, payload);
          if (result?.success) pushCount += 1;
          if (result?.shouldRemoveToken) {
            await db.from("user_device_tokens").delete().eq("device_token", deviceToken);
          }
        }
      }
    } catch (e) {
      console.error("[notify-scenario-results] notify user error:", userId, e);
    }
  }

  return pushCount;
}

async function createDatabaseNotification(
  db: ReturnType<typeof createClient>,
  params: {
    user_id: string;
    type: string;
    title: string;
    message: string;
    content_id?: string;
    content_type?: string;
    content_title?: string;
  }
) {
  // Mirror app’s schema best-effort
  const insertRow = {
    user_id: params.user_id,
    type: params.type,
    title: params.title,
    message: params.message,
    actor_id: "", // system
    actor_avatar_url: null,
    content_id: params.content_id ?? null,
    content_type: params.content_type ?? null,
    content_title: params.content_title ?? null,
    is_read: false,
    unified_data: {
      scenarioId: params.content_id ?? "",
      scenarioTitle: params.content_title ?? ""
    }
  };

  const { error } = await db.from("notifications").insert(insertRow);
  if (error) {
    console.error("[notify-scenario-results] insert notification error:", error);
  }
}

function buildNotificationPayload(args: {
  title: string;
  body: string;
  type?: string;
  data?: Record<string, unknown>;
  badge?: number;
}) {
  // Minimal APNs payload with optional deep link fields
  return {
    aps: {
      alert: { title: args.title, body: args.body },
      badge: args.badge ?? 1,
      sound: "default",
      category: args.type ? `${args.type.toUpperCase()}_CATEGORY` : "DEFAULT"
    },
    type: args.type ?? "scenario_results",
    content_type: "scenario",
    ...args.data
  };
}

function hasAPNsConfig() {
  const apnsKeyId = Deno.env.get("APNS_KEY_ID");
  const apnsTeamId = Deno.env.get("APNS_TEAM_ID");
  const apnsPrivateKey = Deno.env.get("APNS_PRIVATE_KEY");
  const apnsBundleId = Deno.env.get("APNS_BUNDLE_ID") || Deno.env.get("APNS_BUNDLE_ID_DEBUG");
  return Boolean(apnsKeyId && apnsTeamId && apnsPrivateKey && apnsBundleId);
}

async function sendViaAPNs(deviceToken: string, payload: any) {
  try {
    const apnsEnv = Deno.env.get("APNS_ENVIRONMENT") || "production";
    const apnsUrl = apnsEnv === "sandbox"
      ? "https://api.sandbox.push.apple.com"
      : "https://api.push.apple.com";
    const apnsKeyId = Deno.env.get("APNS_KEY_ID")!;
    const apnsTeamId = Deno.env.get("APNS_TEAM_ID")!;
    const apnsPrivateKey = Deno.env.get("APNS_PRIVATE_KEY")!;
    const apnsBundleId = (apnsEnv === "sandbox" && Deno.env.get("APNS_BUNDLE_ID_DEBUG"))
      ? Deno.env.get("APNS_BUNDLE_ID_DEBUG")!
      : Deno.env.get("APNS_BUNDLE_ID")!;

    const jwt = await createAPNsJWT(apnsKeyId, apnsTeamId, apnsPrivateKey);

    const headers = {
      "Authorization": `bearer ${jwt}`,
      "apns-topic": apnsBundleId,
      "apns-push-type": "alert",
      "Content-Type": "application/json"
    };

    const res = await fetch(`${apnsUrl}/3/device/${deviceToken}`, {
      method: "POST",
      headers,
      body: JSON.stringify(payload)
    });

    if (res.ok) return { success: true };
    const errorText = await res.text();
    console.error("[notify-scenario-results] APNs error:", res.status, errorText);
    if (res.status === 400 && errorText.includes("BadDeviceToken")) {
      return { success: false, error: "BadDeviceToken", shouldRemoveToken: true };
    }
    return { success: false, error: errorText };
  } catch (e: any) {
    console.error("[notify-scenario-results] APNs send error:", e?.message || e);
    return { success: false, error: e?.message || String(e) };
  }
}

async function createAPNsJWT(keyId: string, teamId: string, privateKey: string): Promise<string> {
  try {
    const pemHeader = "-----BEGIN PRIVATE KEY-----";
    const pemFooter = "-----END PRIVATE KEY-----";
    let cleanKey = privateKey.replace(pemHeader, "").replace(pemFooter, "").replace(/\s/g, "");
    const keyData = Uint8Array.from(atob(cleanKey), (c) => c.charCodeAt(0));

    const cryptoKey = await crypto.subtle.importKey(
      "pkcs8",
      keyData,
      { name: "ECDSA", namedCurve: "P-256" },
      false,
      ["sign"]
    );

    const header = { alg: "ES256", kid: keyId };
    const payload = { iss: teamId, iat: Math.floor(Date.now() / 1000) };

    const encoder = new TextEncoder();
    const base64url = (input: string) =>
      btoa(input).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");

    const headerB64 = base64url(JSON.stringify(header));
    const payloadB64 = base64url(JSON.stringify(payload));
    const signingInput = `${headerB64}.${payloadB64}`;

    const signature = await crypto.subtle.sign(
      { name: "ECDSA", hash: "SHA-256" },
      cryptoKey,
      encoder.encode(signingInput)
    );

    const signatureB64 = btoa(String.fromCharCode(...new Uint8Array(signature)))
      .replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");

    return `${signingInput}.${signatureB64}`;
  } catch (e) {
    console.error("[notify-scenario-results] JWT creation error:", e);
    return "development-mode-jwt";
  }
}


