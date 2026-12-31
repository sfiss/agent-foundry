import { homedir } from "node:os";
import type { PluginServerContext } from "@getpaseo/plugin/server";
import { Jobs, loadConfig, readSandboxes } from "./server/jobs";
import {
  createSandbox,
  listJobs,
  listSandboxes,
  readConfig,
  recreateSandbox,
  removeSandbox,
  watchJob,
  type CreateInput,
} from "./shared/sandboxes";

// af runs without a shell, so expand a leading ~ in a directory as a shell would.
function expandHome(path: string): string {
  return path === "~" || path.startsWith("~/") ? homedir() + path.slice(1) : path;
}

// Options first, then the mode and its source after --, so a source cannot pass as an option.
function createArgs({ mode, source, name, project, branch, tools }: CreateInput): string[] {
  const args = ["create", "--with", withPaseo(tools)];
  if (name) args.push("--name", name);
  if (project) args.push("--project", project);
  if (branch && mode === "clone") args.push("--branch", branch);
  return [...args, "--", mode, mode === "local" ? expandHome(source) : source];
}

function withPaseo(tools: string[]): string {
  return [...tools, "paseo"].join(",");
}

export default function contribute(server: PluginServerContext) {
  // The control daemon must never start an agent on the host machine. Agents start on a sandbox's
  // daemon, reached as a connected host. Marked required, so the daemon stops rather than run without it.
  const removeHook = server.addHook("agent.open.before", async () => {
    throw new Error("AgentFoundry: agents run only in sandboxes. Start this agent on a sandbox host.");
  });

  // Manages sandboxes through af, which adds and removes each one as a host of this daemon.
  const jobs = new Jobs();
  server.handle(readConfig, () => {
    try {
      const { afPath } = loadConfig(server.dataDir);
      return { status: "ready" as const, afPath };
    } catch (error) {
      return { status: "missing" as const, error: (error as Error).message };
    }
  });
  server.handle(listSandboxes, () => readSandboxes(loadConfig(server.dataDir)));
  server.handle(createSandbox, (input) => jobs.start(loadConfig(server.dataDir), createArgs(input)));
  server.handle(recreateSandbox, ({ name, tools }) =>
    jobs.start(loadConfig(server.dataDir), ["create", "--recreate", "--with", withPaseo(tools), "--", name]),
  );
  server.handle(removeSandbox, ({ name }) => jobs.start(loadConfig(server.dataDir), ["rm", name]));
  server.handle(listJobs, () => jobs.list());
  server.handle(watchJob, (input, context) => jobs.watch(input, context));

  return removeHook;
}
