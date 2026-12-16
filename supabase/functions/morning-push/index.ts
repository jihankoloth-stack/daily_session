import { createClient } from "npm:@supabase/supabase-js@2";

type Delivery = {
  notification_id: string;
  device_id: string;
  attempts: number;
  platform: "android" | "ios";
  token: string;
  title: string;
  message: string;
};

Deno.serve(async (request) => {
  const schedulerSecret = Deno.env.get("MORNING_PUSH_JOB_SECRET");
  if (request.method !== "POST" || !schedulerSecret ||
      request.headers.get("Authorization") !== "Bearer " + schedulerSecret) {
    return new Response("Unauthorized", { status: 401 });
  }

  const gatewayUrl = Deno.env.get("MORNING_PUSH_GATEWAY_URL");
  const gatewaySecret = Deno.env.get("MORNING_PUSH_GATEWAY_SECRET");
  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!gatewayUrl || !gatewaySecret || !supabaseUrl || !serviceKey ||
      new URL(gatewayUrl).protocol !== "https:") {
    return new Response("Push gateway is not configured", { status: 503 });
  }

  const database = createClient(supabaseUrl, serviceKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data, error } = await database.rpc("morning_claim_push");
  if (error) return new Response("Unable to claim deliveries", { status: 500 });

  let writeFailures = 0;
  await Promise.all((data as Delivery[]).map(async (delivery) => {
    let accepted = false;
    let terminal = false;
    try {
      const response = await fetch(gatewayUrl, {
        method: "POST",
        redirect: "error",
        signal: AbortSignal.timeout(8000),
        headers: {
          Authorization: "Bearer " + gatewaySecret,
          "Content-Type": "application/json",
          "Idempotency-Key": delivery.notification_id + ":" + delivery.device_id,
        },
        body: JSON.stringify({
          platform: delivery.platform,
          token: delivery.token,
          title: delivery.title,
          body: delivery.message,
          notificationId: delivery.notification_id,
        }),
      });
      accepted = response.ok;
      terminal = response.status === 410;
      await response.body?.cancel();
    } catch {
      // Leave the delivery eligible for retry after the lease expires.
    }

    const changes = accepted
      ? { delivered_at: new Date().toISOString() }
      : terminal
      ? { terminal: true }
      : { available_at: new Date(Date.now() + Math.min(60, 2 ** delivery.attempts) * 60_000).toISOString() };
    const { error: writeError } = await database.from("morning_push_deliveries").update(changes)
      .eq("notification_id", delivery.notification_id).eq("device_id", delivery.device_id)
      .eq("attempts", delivery.attempts);
    if (writeError) writeFailures++;
  }));

  return Response.json({ claimed: data.length, writeFailures }, { status: writeFailures ? 500 : 200 });
});
