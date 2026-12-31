import { execFile, spawn } from "node:child_process";
import { randomUUID } from "node:crypto";
import { readFileSync, statSync } from "node:fs";
import { isAbsolute, join } from "node:path";
import { promisify } from "node:util";
import type { PluginSubscriptionContext } from "@getpaseo/plugin/server";
import { z } from "zod";
import { afConfig, sandbox, type AfConfig, type JobEvent, type JobSummary, type Sandbox } from "../shared/sandboxes";

const setupHint = "Run af setup paseo from the directory where af should create af-mounts/.";

// Reads the config that `af setup paseo` wrote, at every use, so a rerun takes effect at once.
export function loadConfig(dataDir: string): AfConfig {
  let config: AfConfig;
  try {
    config = afConfig.parse(JSON.parse(readFileSync(join(dataDir, "af.json"), "utf8")));
  } catch {
    throw new Error(`The af plugin has no valid config. ${setupHint}`);
  }
  if (!isAbsolute(config.afPath)) throw new Error(`The af path in the config is not absolute. ${setupHint}`);
  if (!isAbsolute(config.launchDir) || !isDirectory(config.launchDir)) {
    throw new Error(`The launch directory ${config.launchDir} does not exist. ${setupHint}`);
  }
  return config;
}

// af runs in the launch directory with the PATH it was set up with.
function afOptions({ launchDir, path }: AfConfig) {
  return { cwd: launchDir, env: path ? { ...process.env, PATH: path } : process.env };
}

export async function readSandboxes(config: AfConfig): Promise<Sandbox[]> {
  let stdout: string;
  try {
    ({ stdout } = await promisify(execFile)(config.afPath, ["ls", "--json"], { ...afOptions(config), timeout: 30_000 }));
  } catch (error) {
    const { killed, stderr, message } = error as { killed?: boolean; stderr?: string; message: string };
    throw new Error(killed ? "af ls did not answer within 30 seconds." : stderr?.trim() || message);
  }
  try {
    return z.array(sandbox).parse(JSON.parse(stdout));
  } catch {
    throw new Error("The plugin cannot read this af's sandbox list. Run af setup paseo again to reload the plugin.");
  }
}

interface Job extends JobSummary {
  events: JobEvent[];
  size: number;
  listeners: Set<(event: JobEvent) => void>;
}

const maxJobs = 20;
const maxOutput = 512 * 1024;

// af runs as a child of the plugin process and keeps running when a client disconnects. Jobs live
// in memory: a plugin reload or daemon restart forgets them, but not the sandboxes they made.
export class Jobs {
  private jobs = new Map<string, Job>();

  start(config: AfConfig, args: string[]): { jobId: string } {
    const job: Job = {
      id: randomUUID(),
      command: ["af", ...args].join(" "),
      startedAt: new Date().toISOString(),
      status: "running",
      events: [],
      size: 0,
      listeners: new Set(),
    };
    this.add(job);

    const child = spawn(config.afPath, args, { ...afOptions(config), stdio: ["ignore", "pipe", "pipe"] });
    const output = (chunk: Buffer) => this.emit(job, { type: "output", text: chunk.toString() });
    child.stdout.on("data", output);
    child.stderr.on("data", output);
    child.once("error", (error) => this.finish(job, "failed", `Cannot run ${config.afPath}: ${error.message}`));
    child.once("close", (code, signal) => {
      if (code === 0) this.finish(job, "succeeded", "af finished.");
      else this.finish(job, "failed", signal ? `af stopped by ${signal}.` : `af exited with code ${code}.`);
    });
    return { jobId: job.id };
  }

  list(): JobSummary[] {
    return [...this.jobs.values()].reverse().map(({ id, command, startedAt, status }) => ({ id, command, startedAt, status }));
  }

  async watch({ jobId }: { jobId: string }, { push, signal }: PluginSubscriptionContext<JobEvent>): Promise<void> {
    const job = this.jobs.get(jobId);
    if (!job) throw new Error(`Unknown job ${jobId}. Jobs are forgotten when the plugin reloads.`);
    const queue = [...job.events];
    let wake: (() => void) | undefined;
    const listener = (event: JobEvent) => {
      queue.push(event);
      wake?.();
    };
    job.listeners.add(listener);
    try {
      while (!signal.aborted) {
        let event: JobEvent | undefined;
        while ((event = queue.shift())) {
          await push(event);
          if (event.type === "exit") return;
        }
        await new Promise<void>((resolve) => {
          wake = resolve;
          signal.addEventListener("abort", () => resolve(), { once: true });
        });
        wake = undefined;
      }
    } finally {
      job.listeners.delete(listener);
    }
  }

  private add(job: Job) {
    this.jobs.set(job.id, job);
    for (const old of this.jobs.values()) {
      if (this.jobs.size <= maxJobs) break;
      if (old.status !== "running") this.jobs.delete(old.id);
    }
  }

  private finish(job: Job, status: "succeeded" | "failed", detail: string) {
    if (job.status !== "running") return;
    job.status = status;
    this.emit(job, { type: "exit", status, detail });
  }

  // Keeps the newest output when a job prints more than the cap.
  private emit(job: Job, event: JobEvent) {
    job.events.push(event);
    job.size += event.type === "output" ? event.text.length : 0;
    while (job.size > maxOutput && job.events[0]?.type === "output") {
      job.size -= (job.events.shift() as { text: string }).text.length;
    }
    for (const listener of job.listeners) listener(event);
  }
}

function isDirectory(path: string): boolean {
  try {
    return statSync(path).isDirectory();
  } catch {
    return false;
  }
}
