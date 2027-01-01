import assert from "node:assert/strict";
import { mkdtemp, rm, writeFile } from "node:fs/promises";
import { registerHooks } from "node:module";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";
import { setTimeout as sleep } from "node:timers/promises";

// Paseo compiles extensionless TypeScript imports. Use Node's native type stripping in tests.
registerHooks({
  resolve(specifier, context, next) {
    if (specifier.startsWith(".") && !/\.[a-z]+$/.test(specifier) && context.parentURL?.endsWith(".ts")) {
      return next(specifier + ".ts", context);
    }
    return next(specifier, context);
  },
});
const { Logins } = await import("../server/logins.ts");

const account = "test-owner";
const codexLink = "https://auth.openai.com/oauth/authorize?state=synthetic-state&redirect_uri=http%3A%2F%2F127.0.0.1%3A1457%2Fauth%2Fcallback";
const callback = "http://127.0.0.1:1457/auth/callback";

async function start(t, agent, script) {
  const dir = await mkdtemp(join(tmpdir(), "af-plugin-login-"));
  const afPath = join(dir, "af");
  await writeFile(afPath, "#!/bin/sh\n" + script, { mode: 0o700 });
  const logins = new Logins();
  t.after(async () => {
    logins.stop();
    await rm(dir, { recursive: true, force: true });
  });
  const attempt = logins.start({ afPath, path: "" }, { name: "test-sandbox", agent }, account);
  return {
    read: () => logins.read(attempt, account),
    submit: (response) => logins.submit({ ...attempt, response }, account),
  };
}

async function expectStatus(attempt, status) {
  const end = Date.now() + 2000;
  let state = attempt.read();
  while (state.status !== status && Date.now() < end) {
    await sleep(10);
    state = attempt.read();
  }
  assert.equal(state.status, status);
  return state;
}

for (const endpoint of ["https://claude.ai/oauth/authorize", "https://claude.com/cai/oauth/authorize"]) {
  test(`Claude exposes the opaque authorize link from ${new URL(endpoint).hostname}`, async (t) => {
    const link = endpoint + "?synthetic-opaque-token";
    const attempt = await start(t, "claude", `printf '%s\\n' 'https://other.invalid/oauth/authorize?state=synthetic-state' '${link}'
IFS= read -r code && [ "$code" = 'synthetic-code#synthetic-state' ]`);
    assert.deepEqual(await expectStatus(attempt, "ready"), { status: "ready", url: link });
    await attempt.submit("synthetic-code#synthetic-state");
    await expectStatus(attempt, "succeeded");
  });
}

test("a stale Codex callback leaves the same attempt ready for the current callback", async (t) => {
  const suffix = "synthetic-state.onboarding_entrypoint%3Dlife_sciences";
  const attempt = await start(t, "codex", `printf '%s\\n' '${codexLink}'
IFS= read -r url && [ "$url" = '${callback}?code=synthetic-code&state=${suffix}' ]`);
  await expectStatus(attempt, "ready");
  await assert.rejects(attempt.submit(callback + "?code=old-code&state=stale-state"), /this Codex sign-in/);
  assert.deepEqual(attempt.read(), { status: "ready", url: codexLink });
  await attempt.submit(callback + "?code=synthetic-code&state=" + suffix);
  await expectStatus(attempt, "succeeded");
});

test("Codex distinguishes a failed exchange from a lost relay", async (t) => {
  for (const [code, expected] of [[1, "failed"], [255, "unknown"]]) {
    const attempt = await start(t, "codex", `printf '%s\\n' '${codexLink}'
IFS= read -r url
exit ${code}`);
    await expectStatus(attempt, "ready");
    await attempt.submit(callback + "?error=access_denied&state=synthetic-state");
    await expectStatus(attempt, expected);
  }
});

test("a missing agent is distinguished from a failed sign-in", async (t) => {
  const attempt = await start(t, "claude", "exit 127\n");
  await expectStatus(attempt, "missing");
});
