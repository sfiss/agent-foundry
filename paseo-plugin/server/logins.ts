import { spawn, type ChildProcessWithoutNullStreams } from "node:child_process";
import { randomUUID } from "node:crypto";
import type { Readable } from "node:stream";
import type { LoginAgent, LoginAttempt, LoginState, LoginTarget } from "../shared/logins";
import type { AfConfig } from "../shared/sandboxes";
import { afOptions } from "./jobs";

const browserWait = 5 * 60_000;
// Allow the sandbox deadline, kill grace and SSH keepalive window before abandoning the relay.
const finishingWatchdog = 6 * 60_000 + 2_000 + 45_000;
const claudeEndpoints = ["https://claude.ai/oauth/authorize", "https://claude.com/cai/oauth/authorize"];
const codexEndpoint = "https://auth.openai.com/oauth/authorize";
// The pinned Codex CLI allows this one suffix on the otherwise exact state.
const codexStateSuffix = ".onboarding_entrypoint=life_sciences";

function signInUrl(agent: LoginAgent, line: string): string | undefined {
  const match = line.match(/https:\/\/[^\s]+/);
  if (!match) return;
  try {
    const url = new URL(match[0]);
    if (url.username || url.password || !url.search) return;
    const endpoint = url.origin + url.pathname;
    // Claude may print an opaque query instead of a named state parameter.
    if (agent === "claude" && claudeEndpoints.includes(endpoint)) return url.href;
    if (agent === "codex" && endpoint === codexEndpoint &&
        url.searchParams.getAll("state").length === 1 && url.searchParams.get("state")) return url.href;
  } catch {
    // CLI diagnostics can contain malformed URLs.
  }
}

// Codex advertises the port it bound in redirect_uri. The pinned CLI uses 1455 or 1457.
function codexCallbackPort(url: string): string | undefined {
  const callback = new URL(url).searchParams.get("redirect_uri");
  return /^http:\/\/(?:localhost|127\.0\.0\.1):(1455|1457)\/auth\/callback$/.exec(callback ?? "")?.[1];
}

function matchesCodexCallback(response: string, signIn: string): boolean {
  const match = /^http:\/\/(?:localhost|127\.0\.0\.1):(1455|1457)\/auth\/callback\?([A-Za-z0-9._~%&=+:-]+)$/.exec(response);
  if (!match || match[1] !== codexCallbackPort(signIn)) return false;
  const query = new URLSearchParams(match[2]);
  const hasOneValue = (name: string) => query.getAll(name).length === 1 && !!query.get(name);
  const callbackState = query.get("state");
  const signInState = new URL(signIn).searchParams.get("state");
  return hasOneValue("state") && !!signInState &&
    (callbackState === signInState || callbackState === signInState + codexStateSuffix) &&
    ((hasOneValue("code") && !query.has("error")) || (hasOneValue("error") && !query.has("code")));
}

// Keep only a partial line while looking for the provider URL. Never replay the CLI transcript.
function watchOutput(stream: Readable, agent: LoginAgent, found: (url: string) => void) {
  let partial = "";
  stream.setEncoding("utf8").on("data", (chunk: string) => {
    const lines = (partial + chunk).split("\n");
    partial = (lines.pop() ?? "").slice(-8192);
    for (const line of lines) {
      const url = signInUrl(agent, line);
      if (url) found(url);
    }
  });
  stream.once("end", () => {
    const url = signInUrl(agent, partial);
    if (url) found(url);
  });
}

interface Attempt {
  id: string;
  accountId: string;
  child: ChildProcessWithoutNullStreams;
  state: LoginState;
  closed: boolean;
  expiry?: ReturnType<typeof setTimeout>;
  killTimer?: ReturnType<typeof setTimeout>;
}

function keyOf({ name, agent }: LoginTarget): string {
  return `${name}/${agent}`;
}

// An attempt can survive a temporary disconnect while the user is in the browser. The process,
// provider link and result stay in memory and never enter the usual job history.
export class Logins {
  private attempts = new Map<string, Attempt>();

  start(config: AfConfig, target: LoginTarget, accountId: string): LoginAttempt {
    const key = keyOf(target);
    const previous = this.attempts.get(key);
    if (previous && !previous.closed) {
      if (previous.accountId !== accountId) throw new Error("A sign-in for this agent is already running.");
      if (previous.killTimer) throw new Error("The previous sign-in is still stopping.");
      return { ...target, id: previous.id };
    }
    clearTimeout(previous?.expiry);

    const child = spawn(config.afPath, ["login", "--relay", target.name, target.agent], {
      ...afOptions(config),
      stdio: ["pipe", "pipe", "pipe"],
    });
    const attempt: Attempt = { id: randomUUID(), accountId, child, state: { status: "starting" }, closed: false };
    this.attempts.set(key, attempt);

    const found = (url: string) => {
      if (attempt.state.status !== "starting") return;
      if (target.agent === "codex" && !codexCallbackPort(url)) return;
      attempt.state = { status: "ready", url };
    };
    watchOutput(child.stdout, target.agent, found);
    watchOutput(child.stderr, target.agent, found);
    child.stdin.on("error", () => {});
    child.on("error", () => {});
    attempt.expiry = setTimeout(() => this.end(attempt, "expired"), browserWait).unref();
    child.once("close", (code) => {
      clearTimeout(attempt.expiry);
      clearTimeout(attempt.killTimer);
      attempt.closed = true;
      if (["starting", "ready", "finishing"].includes(attempt.state.status)) {
        const finishing = attempt.state.status === "finishing";
        let status: LoginState["status"] = "failed";
        if (finishing && (code === null || code >= 128)) status = "unknown";
        else if (code === 124 || code === 137) status = "expired";
        else if (code === 75) status = "busy";
        else if (code === 76) status = "already-signed-in";
        else if (code === 127 && attempt.state.status === "starting") status = "missing";
        else if (code === 0 && finishing) status = "succeeded";
        attempt.state = { status };
      }
      if (this.attempts.get(key) === attempt) {
        attempt.expiry = setTimeout(() => this.attempts.delete(key), browserWait).unref();
      }
    });
    return { ...target, id: attempt.id };
  }

  read(input: LoginAttempt, accountId: string): LoginState {
    return this.lookup(input, accountId).state;
  }

  async submit(input: LoginAttempt & { response: string }, accountId: string) {
    const attempt = this.lookup(input, accountId);
    if (attempt.state.status !== "ready" || attempt.child.stdin.destroyed) {
      throw new Error("This sign-in is no longer waiting for a browser response.");
    }
    if (input.agent === "codex" && !matchesCodexCallback(input.response, attempt.state.url)) {
      throw new Error("Paste the full callback URL from this Codex sign-in.");
    }
    clearTimeout(attempt.expiry);
    attempt.state = { status: "finishing" };
    attempt.expiry = setTimeout(() => this.end(attempt, "unknown"), finishingWatchdog).unref();
    await new Promise<void>((resolve, reject) => {
      attempt.child.stdin.write(input.response + "\n", (error) => {
        if (error) reject(new Error("Could not send the browser response."));
        else resolve();
      });
    });
    return {};
  }

  cancel(input: LoginAttempt, accountId: string) {
    const attempt = this.lookup(input, accountId);
    if (attempt.state.status === "finishing") {
      throw new Error("The agent is already finishing sign-in.");
    }
    this.end(attempt, "cancelled");
    return {};
  }

  stop() {
    for (const attempt of this.attempts.values()) {
      clearTimeout(attempt.expiry);
      if (attempt.state.status === "finishing") attempt.child.stdin.end();
      else this.end(attempt, "cancelled");
    }
    this.attempts.clear();
  }

  private lookup(input: LoginAttempt, accountId: string): Attempt {
    const attempt = this.attempts.get(keyOf(input));
    if (attempt?.id !== input.id || attempt.accountId !== accountId) {
      throw new Error("This sign-in is no longer active.");
    }
    return attempt;
  }

  private end(attempt: Attempt, status: "cancelled" | "expired" | "unknown") {
    if (attempt.closed || attempt.killTimer) return;
    attempt.state = { status };
    attempt.child.stdin.end();
    attempt.killTimer = setTimeout(() => attempt.child.kill(), 2000).unref();
  }
}
