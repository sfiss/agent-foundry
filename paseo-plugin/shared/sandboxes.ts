import { defineRpc, defineSubscription } from "@getpaseo/plugin";
import { z } from "zod";

// How the control daemon runs af, written by `af setup paseo` to af.json in the plugin's data
// directory. GUI apps start with a minimal PATH, so it records the PATH af was set up with.
export const afConfig = z.object({
  afPath: z.string(),
  launchDir: z.string(),
  path: z.string(),
});
export type AfConfig = z.infer<typeof afConfig>;

export const readConfig = defineRpc({
  name: "sandbox.config",
  input: z.object({}),
  output: z.discriminatedUnion("status", [
    z.object({ status: z.literal("ready"), afPath: z.string(), launchDir: z.string() }),
    z.object({ status: z.literal("missing"), error: z.string() }),
  ]),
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

// The format of `af ls --json`. af defines it, so it does not follow a change of sandbox runtime.
export const sandbox = z.object({
  name: z.string(),
  project: z.string(),
  mode: z.enum(modes),
  // missing: the sandbox is gone, but this daemon still has it as a host.
  status: z.enum(["running", "stopped", "missing", "unknown"]),
  created: z.string().nullable(),
  tools: z.array(z.string()).nullable(),
  paseo: z.enum(["online", "offline", "none", "unknown"]),
  folders: z.object({ workdir: z.string(), persistent: z.string(), data: z.string() }),
  connect: z.string(),
});
export type Sandbox = z.infer<typeof sandbox>;

export const listSandboxes = defineRpc({
  name: "sandbox.list",
  input: z.object({}),
  output: z.array(sandbox),
});

export const removeSandbox = defineRpc({
  name: "sandbox.remove",
  input: sandbox.pick({ project: true, mode: true }),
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
