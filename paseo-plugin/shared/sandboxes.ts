import { defineRpc, defineSubscription } from "@getpaseo/plugin";
import { z } from "zod";

// How the control daemon runs af, written by `af setup paseo` to af.json in the plugin's data
// directory. GUI apps start with a minimal PATH, so it records the PATH af was set up with.
export const afConfig = z.object({
  afPath: z.string(),
  path: z.string(),
});
export type AfConfig = z.infer<typeof afConfig>;

export const readConfig = defineRpc({
  name: "sandbox.config",
  input: z.object({}),
  output: z.discriminatedUnion("status", [
    z.object({ status: z.literal("ready"), afPath: z.string() }),
    z.object({ status: z.literal("missing"), error: z.string() }),
  ]),
});

// local: a directory on this host. clone: a repository URL. empty: a name.
export const modes = ["local", "clone", "empty"] as const;
// paseo is always added, so the new sandbox registers on this daemon.
export const tools = ["claude", "codex", "vscode"] as const;

const optionalName = z.string().trim().optional();

// source: in local mode the name of a subfolder of the projects folder; the server accepts only
// one that af dirs lists. In clone mode a repository URL, in empty mode a name.
export const createInput = z.object({
  mode: z.enum(modes),
  source: z.string().trim().min(1),
  name: optionalName,
  project: optionalName,
  branch: optionalName,
  tools: z.array(z.enum(tools)),
});
export type CreateInput = z.infer<typeof createInput>;

// paseo is always added, so the sandbox registers on this daemon.
export function withPaseo(tools: readonly string[]): string {
  return [...tools, "paseo"].join(",");
}

// The af arguments for a create, built in one place for the command that runs and its preview.
// Options first, then the mode and its source after --, so a source cannot pass as an option.
// In local mode the source is the chosen folder's path.
export function createArgs({ mode, source, name, project, branch, tools }: CreateInput, localPath: string): string[] {
  const args = ["create", "--with", withPaseo(tools)];
  if (name) args.push("--name", name);
  if (project) args.push("--project", project);
  if (branch && mode === "clone") args.push("--branch", branch);
  return [...args, "--", mode, mode === "local" ? localPath : source];
}

export const createSandbox = defineRpc({
  name: "sandbox.create",
  input: createInput,
  output: z.object({ jobId: z.string() }),
});

// The format of `af ls --json`. af defines it, so it does not follow a change of sandbox runtime.
export const sandbox = z.object({
  name: z.string(),
  project: z.string(),
  mode: z.enum(modes),
  // The directory (local) or URL (clone); null for empty.
  source: z.string().nullable(),
  // missing: the sandbox is gone, but this daemon still has it as a host.
  status: z.enum(["running", "stopped", "missing", "unknown"]),
  created: z.string().nullable(),
  tools: z.array(z.string()),
  paseo: z.enum(["online", "offline", "none", "unknown"]),
  // The sandbox's GitHub repository and whether this host stores a token for it; null without one.
  // unknown: this host has no supported secret store.
  github: z.object({ repo: z.string(), token: z.enum(["stored", "missing", "unknown"]) }).nullable(),
  folders: z.object({ workdir: z.string(), shared: z.string(), worktrees: z.string(), data: z.string() }),
  connect: z.string(),
});
export type Sandbox = z.infer<typeof sandbox>;

export const listSandboxes = defineRpc({
  name: "sandbox.list",
  input: z.object({}),
  output: z.array(sandbox),
});

// The format of `af logins --json <sandbox>`: whether each agent in a running sandbox is signed in.
// unknown: the agent is missing from the sandbox, or its status check failed.
export const agentLogins = z.record(z.string(), z.enum(["signed-in", "signed-out", "unknown"]));
export type AgentLogins = z.infer<typeof agentLogins>;

export const readLogins = defineRpc({
  name: "sandbox.logins",
  input: sandbox.pick({ name: true }),
  output: agentLogins,
});

// Replaces the sandbox with these tools, keeping its mode, source and host folders.
export const recreateSandbox = defineRpc({
  name: "sandbox.recreate",
  input: z.object({ name: z.string(), tools: z.array(z.enum(tools)) }),
  output: z.object({ jobId: z.string() }),
});

// The format of `af dirs --json`: the direct subfolders of the projects folder that
// `af setup --projects` recorded, for choosing a local mode directory. projects is null without one.
export const projectDirs = z.object({
  projects: z.string().nullable(),
  dirs: z.array(z.object({ name: z.string(), path: z.string(), git: z.boolean() })),
});

// Resolves a local mode choice to its folder. Accepts only a subfolder that af dirs lists, so the
// app mounts nothing outside the projects folder, whatever a client sends.
export function localFolder({ projects, dirs }: z.infer<typeof projectDirs>, name: string): string {
  if (!projects) throw new Error("No projects folder is set. Run on this host: af setup --projects <dir>");
  const dir = dirs.find((d) => d.name === name);
  if (!dir) {
    const names = dirs.map((d) => d.name).join(", ") || "none";
    throw new Error(`${name} is not a folder in your projects folder ${projects}. Choose one of: ${names}.`);
  }
  return dir.path;
}

export const listDirs = defineRpc({
  name: "sandbox.dirs",
  input: z.object({}),
  output: projectDirs,
});

export const removeSandbox = defineRpc({
  name: "sandbox.remove",
  input: sandbox.pick({ name: true }),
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
