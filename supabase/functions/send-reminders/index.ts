// POST /functions/v1/send-reminders (docs/api_contract.md 6.8). Called by pg_cron.
import { reminderSender } from "../_shared/reminder_sender.ts";
import { smsProvider } from "../_shared/sms.ts";

Deno.serve(reminderSender({
  supabaseUrl: Deno.env.get("SUPABASE_URL")!,
  serviceRoleKey: Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
  cronSecret: Deno.env.get("REMINDER_CRON_SECRET"),
  sendSms: smsProvider(Deno.env.get("SMS_PROVIDER")),
}));
