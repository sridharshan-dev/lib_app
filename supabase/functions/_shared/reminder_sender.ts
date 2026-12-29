// Sends the SMS rows queued by private.queue_overdue_reminders() (0004).
// Server to server only: the caller proves itself with the cron secret, and
// this is the one place that uses the service role key. Never log phones.
import type { SendSms, Sms } from "./sms.ts";

export interface SenderConfig {
  supabaseUrl: string;
  serviceRoleKey: string;
  cronSecret: string | undefined;
  sendSms: SendSms | null;
  fetch?: typeof fetch;
}

const json = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });

export function reminderSender(config: SenderConfig): (req: Request) => Promise<Response> {
  const call = config.fetch ?? fetch;

  async function rpc(name: string, args: unknown): Promise<Response> {
    const res = await call(`${config.supabaseUrl}/rest/v1/rpc/${name}`, {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        apikey: config.serviceRoleKey,
        Authorization: `Bearer ${config.serviceRoleKey}`,
      },
      body: JSON.stringify(args),
    });
    if (!res.ok) throw new Error(`${name} failed with ${res.status}`);
    return res;
  }

  return async (req) => {
    if (!config.cronSecret || req.headers.get("x-cron-secret") !== config.cronSecret) {
      return json(401, { error_code: "UNAUTHENTICATED", message: "Wrong cron secret." });
    }
    // Checked before claiming, so the rows stay queued.
    const sendSms = config.sendSms;
    if (!sendSms) {
      return json(503, { error_code: "SERVER_ERROR", message: "SMS_PROVIDER is not set." });
    }

    let sent = 0;
    let failed = 0;
    try {
      while (true) {
        const batch = await (await rpc("claim_reminders", { p_limit: 20 })).json() as (Sms & { id: string })[];
        if (batch.length === 0) break;
        await Promise.all(batch.map(async ({ id, ...sms }) => {
          let result: Record<string, unknown>;
          try {
            result = { p_sent: true, p_provider_msg_id: await sendSms(sms) };
            sent++;
          } catch (e) {
            result = { p_sent: false, p_error: e instanceof Error ? e.message : String(e) };
            failed++;
          }
          await rpc("finish_reminder", { p_id: id, ...result });
        }));
      }
    } catch (e) {
      console.error("send-reminders", e instanceof Error ? e.message : e);
      return json(500, { error_code: "SERVER_ERROR", message: "Run stopped early.", sent, failed });
    }
    return json(200, { sent, failed });
  };
}
