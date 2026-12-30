import type { PluginServerContext } from "@getpaseo/plugin/server";
import { Jobs } from "./server/jobs";
import { afSettings, createSandbox, listJobs, watchJob } from "./shared/sandboxes";

export default function contribute(server: PluginServerContext) {
  // The control daemon must never start an agent on the host machine. Agents start on a sandbox's
  // daemon, reached as a connected host. Marked required, so the daemon stops rather than run without it.
  const removeHook = server.addHook("agent.open.before", async () => {
    throw new Error("AgentFoundry: agents run only in sandboxes. Start this agent on a sandbox host.");
  });

  // Creates sandboxes through af, which registers each one on this daemon.
  const settings = server.registerSettings(afSettings);
  const jobs = new Jobs();
  server.handle(createSandbox, async (input) => {
    const current = await settings.read();
    if (current.status !== "ready") throw new Error("The AgentFoundry plugin settings are invalid.");
    return jobs.start(current.values, input);
  });
  server.handle(listJobs, () => jobs.list());
  server.handle(watchJob, (input, context) => jobs.watch(input, context));

  return removeHook;
}
