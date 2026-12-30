import { defineRpc, defineSettings, defineSubscription } from "@getpaseo/plugin";
import { z } from "zod";

// How the control daemon runs af. GUI apps start with a minimal PATH, so af, sbx, jq and paseo
// need an explicit one.
export const afSettings = defineSettings({
  id: "af",
  scope: "host",
  version: 1,
  schema: z.object({
    afPath: z.string().trim().default(""),
    launchDir: z.string().trim().default(""),
    path: z.string().trim().default(""),
  }),
});

export const modes = ["collaboration", "delegation"] as const;
// paseo is always added, so the new sandbox registers on this daemon.
export const tools = ["claude", "codex", "vscode"] as const;

export const createSandbox = defineRpc({
  name: "sandbox.create",
  input: z.object({
    project: z.string().trim().min(1),
    mode: z.enum(modes),
    tools: z.array(z.enum(tools)),
  }),
  output: z.object({ jobId: z.string() }),
});

export const jobSummary = z.object({
  id: z.string(),
  command: z.string(),
  startedAt: z.string(),
  status: z.enum(["running", "succeeded", "failed"]),
});
export type JobSummary = z.infer<typeof jobSummary>;

export const listJobs = defineRpc({
  name: "sandbox.jobs.list",
  input: z.object({}),
  output: z.array(jobSummary),
});

export const jobEvent = z.discriminatedUnion("type", [
  z.object({ type: z.literal("output"), text: z.string() }),
  z.object({ type: z.literal("exit"), status: z.enum(["succeeded", "failed"]), detail: z.string() }),
]);
export type JobEvent = z.infer<typeof jobEvent>;

// Replays a job's output from its start, then streams it live until af exits.
export const watchJob = defineSubscription({
  name: "sandbox.job.watch",
  input: z.object({ jobId: z.string() }),
  event: jobEvent,
});
