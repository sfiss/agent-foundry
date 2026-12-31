import type { PluginServerContext } from "@getpaseo/plugin/server";
import { Jobs, loadConfig, readSandboxes } from "./server/jobs";
import { createSandbox, listJobs, listSandboxes, readConfig, removeSandbox, watchJob } from "./shared/sandboxes";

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
      const { afPath, launchDir } = loadConfig(server.dataDir);
      return { status: "ready" as const, afPath, launchDir };
    } catch (error) {
      return { status: "missing" as const, error: (error as Error).message };
    }
  });
  server.handle(listSandboxes, () => readSandboxes(loadConfig(server.dataDir)));
  server.handle(createSandbox, ({ mode, tools, project }) =>
    jobs.start(loadConfig(server.dataDir), ["--mode", mode, "--with", [...tools, "paseo"].join(","), "--", project]),
  );
  server.handle(removeSandbox, ({ mode, project }) =>
    jobs.start(loadConfig(server.dataDir), ["rm", "--mode", mode, "--", project]),
  );
  server.handle(listJobs, () => jobs.list());
  server.handle(watchJob, (input, context) => jobs.watch(input, context));

  return removeHook;
}
