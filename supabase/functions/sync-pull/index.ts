// POST /functions/v1/sync-pull (docs/api_contract.md 6.2)
import { rpcHandler } from "../_shared/rpc_handler.ts";

Deno.serve(rpcHandler("sync_pull", (body) => ({
  p_school_id: body.school_id,
  p_since_version: body.since_version ?? 0,
  p_limit: body.limit ?? 500,
}), {
  supabaseUrl: Deno.env.get("SUPABASE_URL")!,
  anonKey: Deno.env.get("SUPABASE_ANON_KEY")!,
}));
