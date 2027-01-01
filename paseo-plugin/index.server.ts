import type { PluginServerContext } from "@getpaseo/plugin/server";
import { Logins } from "./server/logins";
import { cancelLogin, readLogin, startLogin, submitLogin } from "./shared/logins";
import { Jobs, loadConfig, readAgentLogins, readDirs, readSandboxes } from "./server/jobs";
import {
  createArgs,
  createSandbox,
  listDirs,
  listJobs,
  listSandboxes,
  localFolder,
  readConfig,
  readLogins,
  recreateSandbox,
  removeSandbox,
  watchJob,
  withPaseo,
} from "./shared/sandboxes";

export default function contribute(server: PluginServerContext) {
  // The control daemon must never start an agent on the host machine. Agents start on a sandbox's
  // daemon, reached as a connected host. Marked required, so the daemon stops rather than run without it.
  const removeHook = server.addHook("agent.open.before", async () => {
    throw new Error("AgentFoundry: agents run only in sandboxes. Start this agent on a sandbox host.");
  });

  // Manages sandboxes through af, which adds and removes each one as a host of this daemon.
  const jobs = new Jobs();
  const logins = new Logins();
  server.handle(readConfig, () => {
    try {
      const { afPath } = loadConfig(server.dataDir);
      return { status: "ready" as const, afPath };
    } catch (error) {
      return { status: "missing" as const, error: (error as Error).message };
    }
  });
  server.handle(listSandboxes, () => readSandboxes(loadConfig(server.dataDir)));
  server.handle(createSandbox, async (input) => {
    const config = loadConfig(server.dataDir);
    const path = input.mode === "local" ? localFolder(await readDirs(config), input.source) : "";
    return jobs.start(config, createArgs(input, path));
  });
  server.handle(recreateSandbox, ({ name, tools }) =>
    jobs.start(loadConfig(server.dataDir), ["create", "--recreate", "--with", withPaseo(tools), "--", name]),
  );
  server.handle(removeSandbox, ({ name }) => jobs.start(loadConfig(server.dataDir), ["rm", name]));
  server.handle(readLogins, ({ name }) => readAgentLogins(loadConfig(server.dataDir), name));
  server.handle(listDirs, () => readDirs(loadConfig(server.dataDir)));
  server.handle(listJobs, () => jobs.list());
  server.handle(watchJob, (input, context) => jobs.watch(input, context));

  server.handle(startLogin, (input, { account }) => logins.start(loadConfig(server.dataDir), input, account.id));
  server.handle(readLogin, (input, { account }) => logins.read(input, account.id));
  server.handle(submitLogin, (input, { account }) => logins.submit(input, account.id));
  server.handle(cancelLogin, (input, { account }) => logins.cancel(input, account.id));

  return () => {
    logins.stop();
    removeHook();
  };
}
