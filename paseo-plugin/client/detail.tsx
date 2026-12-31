import { useRpc } from "@getpaseo/plugin/client";
import { Modal, SettingsAction, SettingsCard, SettingsRow, SettingsSection } from "@getpaseo/plugin/client/ui";
import { useMutation } from "@tanstack/react-query";
import { useState } from "react";
import { Text } from "react-native";
import { removeSandbox, type Sandbox } from "../shared/sandboxes";
import { JobOutput } from "./runs";
import { BackRow, statusLabels, useSandboxes, type ViewProps } from "./view";

const paseoLabels: Record<Sandbox["paseo"], string> = {
  online: "Connected",
  offline: "Saved, not connected",
  none: "Not a host of this daemon",
  unknown: "Unknown",
};

export function Detail({ name, theme, open }: ViewProps & { name: string }) {
  const sandboxes = useSandboxes();
  const sandbox = sandboxes.data?.find((item) => item.name === name);
  const [jobId, setJobId] = useState<string>();
  const [removing, setRemoving] = useState(false);
  const started = (id: string) => {
    setJobId(id);
    setRemoving(true);
  };

  return (
    <>
      <BackRow open={open} />
      {sandbox ? (
        <>
          <Info sandbox={sandbox} />
          <Actions sandbox={sandbox} theme={theme} removing={removing} onStarted={started} />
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
      {jobId ? <JobOutput key={jobId} jobId={jobId} theme={theme} onExit={() => setRemoving(false)} /> : null}
    </>
  );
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

interface ActionsProps extends Pick<ViewProps, "theme"> {
  sandbox: Sandbox;
  removing: boolean;
  onStarted(jobId: string): void;
}

function Actions({ sandbox, theme, removing, onStarted }: ActionsProps) {
  const request = useRpc(removeSandbox);
  const remove = useMutation({ mutationFn: request, onSuccess: ({ jobId }) => onStarted(jobId) });
  const [confirming, setConfirming] = useState(false);

  return (
    <SettingsSection title="Actions">
      <SettingsCard>
        <SettingsAction
          label="Remove sandbox"
          hint="Keeps the folders above, so creating it again restores it."
          error={remove.error?.message}
          actionLabel={remove.isPending || removing ? "Removing…" : "Remove"}
          disabled={remove.isPending || removing}
          onPress={() => setConfirming(true)}
        />
      </SettingsCard>
      <Modal title={`Remove ${sandbox.name}?`} open={confirming} onOpenChange={setConfirming}>
        <Modal.Content>
          <Text style={{ color: theme.colors.foreground }}>
            This stops its running agents and deletes everything stored only inside the sandbox. The workdir, shared,
            worktrees and data folders stay on this machine.
          </Text>
          <SettingsCard>
            <SettingsAction label="Keep it" actionLabel="Cancel" onPress={() => setConfirming(false)} />
            <SettingsAction
              label="Remove the sandbox and its Paseo host"
              actionLabel="Remove"
              onPress={() => {
                setConfirming(false);
                remove.mutate({ name: sandbox.name });
              }}
            />
          </SettingsCard>
        </Modal.Content>
      </Modal>
    </SettingsSection>
  );
}
