import { useRpc } from "@getpaseo/plugin/client";
import { Modal, SettingsAction, SettingsCard, SettingsRow, SettingsSection, SettingsSwitch } from "@getpaseo/plugin/client/ui";
import { useMutation } from "@tanstack/react-query";
import { useState } from "react";
import { Text } from "react-native";
import type { LoginAttempt } from "../shared/logins";
import { LoginActions, LoginFlow } from "./logins";
import { recreateSandbox, removeSandbox, tools, type Sandbox } from "../shared/sandboxes";
import { JobOutput } from "./runs";
import { BackRow, paseoLabels, statusLabels, useSandboxes, type ViewProps } from "./view";

export function Detail({ name, theme, open }: ViewProps & { name: string }) {
  const sandboxes = useSandboxes();
  const sandbox = sandboxes.data?.find((item) => item.name === name);
  const [jobId, setJobId] = useState<string>();
  const [loginAttempt, setLoginAttempt] = useState<LoginAttempt>();
  // Set while a recreate or remove started here runs, so only one runs at a time.
  const [busy, setBusy] = useState(false);
  const started = (id: string) => {
    setJobId(id);
    setBusy(true);
  };

  return (
    <>
      <BackRow open={open} />
      {sandbox ? (
        <>
          <Info sandbox={sandbox} />
          {loginAttempt ? (
            <LoginFlow key={loginAttempt.id} attempt={loginAttempt} theme={theme} onClose={() => setLoginAttempt(undefined)} />
          ) : (
            <LoginActions sandbox={sandbox} disabled={busy} onStart={setLoginAttempt} />
          )}
          <Actions sandbox={sandbox} theme={theme} busy={busy || !!loginAttempt} onStarted={started} />
        </>
      ) : (
        <SettingsSection title={name}>
          <SettingsCard>
            {sandboxes.error ? (
              <SettingsRow label="Cannot list the sandboxes" error={sandboxes.error.message} />
            ) : (
              <SettingsRow label={sandboxes.data ? "This sandbox no longer exists." : "Loading…"} />
            )}
          </SettingsCard>
        </SettingsSection>
      )}
      {jobId ? <JobOutput key={jobId} jobId={jobId} theme={theme} onExit={() => setBusy(false)} /> : null}
    </>
  );
}

// The token is set on the sandbox when af create runs, so a token added later needs another create.
function githubLabel({ name, github }: Sandbox): string {
  if (!github) return "None, no GitHub repository";
  switch (github.token) {
    case "stored":
      return `${github.repo}, token stored on this host`;
    case "missing":
      return `${github.repo}, no token. Add one with af github-token ${name}, then Recreate or run af create again.`;
    case "unknown":
      return `${github.repo}, this host has no supported secret store`;
  }
}

function Info({ sandbox }: { sandbox: Sandbox }) {
  const { name, status, project, mode, source, tools, created, paseo, folders, connect } = sandbox;
  const rows: [string, string][] = [
    ["Status", statusLabels[status]],
    ["Project", project],
    ["Mode", mode],
    ["Source", source ?? "—"],
    ["Tools", tools.join(", ") || "None"],
    ["Created", created ? new Date(created).toLocaleString() : "—"],
    ["Paseo", paseoLabels[paseo]],
    ["GitHub", githubLabel(sandbox)],
    ["Connect", connect],
    ["Workdir", folders.workdir],
    ["Shared folder", folders.shared],
    ["Worktrees", folders.worktrees],
    ["Data folder", folders.data],
  ];
  return (
    <SettingsSection title={name}>
      <SettingsCard>
        {rows.map(([label, value]) => (
          <SettingsRow key={label} label={label} hint={value} />
        ))}
      </SettingsCard>
    </SettingsSection>
  );
}

type Tool = (typeof tools)[number];

interface ActionsProps extends Pick<ViewProps, "theme"> {
  sandbox: Sandbox;
  busy: boolean;
  onStarted(jobId: string): void;
}

const confirmations = {
  recreate: {
    text: "This stops its running agents and deletes everything stored only inside the sandbox, then creates it again with the selected tools. Its mode, source and the workdir, shared, worktrees and data folders stay, so logins and sessions carry over.",
    action: "Replace the sandbox",
    button: "Recreate",
  },
  remove: {
    text: "This stops its running agents and deletes everything stored only inside the sandbox. The workdir, shared, worktrees and data folders stay on this machine. The app keeps showing the sandbox's host and projects: afterwards remove the host on each device under Settings, the host, Remove host.",
    action: "Remove the sandbox and its Paseo host",
    button: "Remove",
  },
};

function Actions({ sandbox, theme, busy, onStarted }: ActionsProps) {
  const recreateRequest = useRpc(recreateSandbox);
  const removeRequest = useRpc(removeSandbox);
  const recreate = useMutation({ mutationFn: recreateRequest, onSuccess: ({ jobId }) => onStarted(jobId) });
  const remove = useMutation({ mutationFn: removeRequest, onSuccess: ({ jobId }) => onStarted(jobId) });
  // Starts from the recorded tools; paseo is always kept, so the sandbox stays a host here.
  const [selected, setSelected] = useState<Tool[]>(tools.filter((tool) => sandbox.tools.includes(tool)));
  const [confirming, setConfirming] = useState<keyof typeof confirmations>();
  const pending = busy || recreate.isPending || remove.isPending;
  const toggle = (tool: Tool, on: boolean) =>
    setSelected((current) => (on ? [...current, tool] : current.filter((t) => t !== tool)));

  return (
    <SettingsSection title="Actions">
      <SettingsCard>
        {tools.map((tool) => (
          <SettingsSwitch key={tool} label={`With ${tool}`} value={selected.includes(tool)} onValueChange={(on) => toggle(tool, on)} />
        ))}
        <SettingsAction
          label="Recreate sandbox"
          hint="Replaces it with the tools above and paseo. Keeps the folders above, including logins and sessions."
          error={recreate.error?.message}
          actionLabel={recreate.isPending ? "Starting…" : "Recreate"}
          disabled={pending}
          onPress={() => setConfirming("recreate")}
        />
        <SettingsAction
          label="Remove sandbox"
          hint="Keeps the folders above, so creating it again restores it."
          error={remove.error?.message}
          actionLabel={remove.isPending ? "Removing…" : "Remove"}
          disabled={pending}
          onPress={() => setConfirming("remove")}
        />
      </SettingsCard>
      <Modal
        title={`${confirming === "recreate" ? "Recreate" : "Remove"} ${sandbox.name}?`}
        open={confirming !== undefined}
        onOpenChange={(open) => (open ? undefined : setConfirming(undefined))}
      >
        <Modal.Content>
          {confirming ? (
            <>
              <Text style={{ color: theme.colors.foreground }}>{confirmations[confirming].text}</Text>
              <SettingsCard>
                <SettingsAction label="Keep it" actionLabel="Cancel" onPress={() => setConfirming(undefined)} />
                <SettingsAction
                  label={confirmations[confirming].action}
                  actionLabel={confirmations[confirming].button}
                  onPress={() => {
                    setConfirming(undefined);
                    if (confirming === "recreate") recreate.mutate({ name: sandbox.name, tools: selected });
                    else remove.mutate({ name: sandbox.name });
                  }}
                />
              </SettingsCard>
            </>
          ) : null}
        </Modal.Content>
      </Modal>
    </SettingsSection>
  );
}
