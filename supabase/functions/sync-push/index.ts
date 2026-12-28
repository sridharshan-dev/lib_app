// POST /functions/v1/sync-push (docs/api_contract.md 6.1)
import { rpcHandler } from "../_shared/rpc_handler.ts";

Deno.serve(rpcHandler("sync_push", (body) => ({
  p_school_id: body.school_id,
  p_device_id: body.device_id ?? null,
  p_mutations: body.mutations,
}), {
  supabaseUrl: Deno.env.get("SUPABASE_URL")!,
  anonKey: Deno.env.get("SUPABASE_ANON_KEY")!,
}));
