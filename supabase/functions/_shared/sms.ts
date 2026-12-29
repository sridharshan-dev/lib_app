// SMS providers. MSG91 is not connected yet: add it here as another case once
// the account and DLT templates exist.

export interface Sms {
  phone: string;
  message: string;
  dlt_template_id: string | null;
}

/** Sends one SMS and returns the provider's message id. Throws on failure. */
export type SendSms = (sms: Sms) => Promise<string>;

/** Null when no provider is chosen, so nothing is ever marked sent by accident. */
export function smsProvider(name: string | undefined): SendSms | null {
  switch (name) {
    case "stub": // development only: records the message as sent, sends nothing
      return () => Promise.resolve(`stub-${crypto.randomUUID()}`);
    default:
      return null;
  }
}
