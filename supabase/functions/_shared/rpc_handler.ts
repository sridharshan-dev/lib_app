// Thin HTTP layer over the Postgres RPCs in 0003_sync_engine.sql.
// The caller's Firebase token is forwarded as is: PostgREST verifies it and the
// RPC checks role and school. Never use the service role key here.

type Body = Record<string, unknown>;

export interface RpcConfig {
  supabaseUrl: string;
  anonKey: string;
  fetch?: typeof fetch;
}

const json = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });

const failure = (status: number, code: string, message: string) =>
  json(status, { error_code: code, message });

export function rpcHandler(
  rpc: string,
  toArgs: (body: Body) => Body,
  config: RpcConfig,
): (req: Request) => Promise<Response> {
  const send = config.fetch ?? fetch;
  return async (req) => {
    if (req.method !== "POST") {
      return failure(405, "VALIDATION_ERROR", "Use POST.");
    }
    const authorization = req.headers.get("Authorization");
    if (!authorization?.startsWith("Bearer ")) {
      return failure(401, "UNAUTHENTICATED", "Sign in again.");
    }

    let body: unknown;
    try {
      body = await req.json();
    } catch {
      body = null;
    }
    if (body === null || typeof body !== "object" || Array.isArray(body)) {
      return failure(400, "VALIDATION_ERROR", "Body must be a JSON object.");
    }

    const res = await send(`${config.supabaseUrl}/rest/v1/rpc/${rpc}`, {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        apikey: config.anonKey,
        Authorization: authorization,
      },
      body: JSON.stringify(toArgs(body as Body)),
    });
    if (res.ok) return json(200, await res.json());

    const error = await res.json().catch(() => ({})) as {
      code?: string;
      message?: string;
      details?: string;
    };
    // PTnnn errors are raised by our own RPCs: message = code, details = text.
    if (error.code?.startsWith("PT") && !error.code.startsWith("PTG")) {
      return failure(res.status, error.message ?? "", error.details ?? "");
    }
    if (res.status === 401) {
      return failure(401, "UNAUTHENTICATED", "Sign in again.");
    }
    if (res.status === 400) {
      return failure(400, "VALIDATION_ERROR", "Request has a missing or invalid field.");
    }
    console.error(rpc, res.status, error.code, error.message);
    return failure(500, "SERVER_ERROR", "Please try again.");
  };
}
