import { defineRpc } from "@getpaseo/plugin";
import { z } from "zod";

export const loginAgents = ["claude", "codex"] as const;
export type LoginAgent = (typeof loginAgents)[number];

const target = z.object({
  name: z.string().regex(/^[a-z0-9][a-z0-9-]{0,53}$/),
  agent: z.enum(loginAgents),
});
export type LoginTarget = z.infer<typeof target>;

const attempt = target.extend({ id: z.string().uuid() });
export type LoginAttempt = z.infer<typeof attempt>;

const loginState = z.union([
  z.object({ status: z.literal("ready"), url: z.string() }),
  z.object({ status: z.enum(["starting", "finishing", "succeeded", "failed", "expired", "cancelled", "busy", "unknown", "missing", "already-signed-in"]) }),
]);
export type LoginState = z.infer<typeof loginState>;

export const startLogin = defineRpc({
  name: "sandbox.login.start",
  input: target,
  output: attempt,
});

export const readLogin = defineRpc({
  name: "sandbox.login.read",
  input: attempt,
  output: loginState,
});

export const submitLogin = defineRpc({
  name: "sandbox.login.submit",
  input: attempt.extend({
    response: z.string().min(1).max(8192).regex(/^[!-~]+$/),
  }),
  output: z.object({}),
});

export const cancelLogin = defineRpc({
  name: "sandbox.login.cancel",
  input: attempt,
  output: z.object({}),
});
