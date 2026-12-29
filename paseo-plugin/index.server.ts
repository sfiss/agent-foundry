import type { PluginServerContext } from "@getpaseo/plugin/server";

// The control daemon must never start an agent on the host machine. Agents start on a sandbox's
// daemon, reached as a connected host. Marked required, so the daemon stops rather than run without it.
export default function contribute(server: PluginServerContext) {
  return server.addHook("agent.open.before", async () => {
    throw new Error("AgentFoundry: agents run only in sandboxes. Start this agent on a sandbox host.");
  });
}
