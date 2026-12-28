// POST /functions/v1/resolve-loan-conflict (docs/api_contract.md 6.3)
import { rpcHandler } from "../_shared/rpc_handler.ts";

Deno.serve(rpcHandler("resolve_loan_conflict", (body) => ({
  p_winning_loan_id: body.winning_loan_id,
  p_losing_loan_id: body.losing_loan_id,
  p_resolution_note: body.resolution_note ?? null,
}), {
  supabaseUrl: Deno.env.get("SUPABASE_URL")!,
  anonKey: Deno.env.get("SUPABASE_ANON_KEY")!,
}));
