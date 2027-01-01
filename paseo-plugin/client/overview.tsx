import { SettingsAction, SettingsCard, SettingsRow, SettingsSection } from "@getpaseo/plugin/client/ui";
import { Runs } from "./runs";
import type { Sandbox } from "../shared/sandboxes";
import { loginsLabel, paseoLabels, statusLabels, useConfig, useLogins, useSandboxes, type ViewProps } from "./view";

export function Overview({ theme, open }: ViewProps) {
  const config = useConfig();
  const sandboxes = useSandboxes();
  const ready = config.data?.status === "ready";

  return (
    <>
      <SettingsSection title="Sandboxes">
        <SettingsCard>
          {config.data?.status === "missing" ? (
            <SettingsRow label="af is not set up" hint={config.data.error} />
          ) : sandboxes.error ? (
            <SettingsRow label="Cannot list the sandboxes" error={sandboxes.error.message} />
          ) : !sandboxes.data ? (
            <SettingsRow label="Loading…" />
          ) : sandboxes.data.length === 0 ? (
            <SettingsRow label="No sandboxes yet." />
          ) : (
            sandboxes.data.map((sandbox) => <SandboxRow key={sandbox.name} sandbox={sandbox} open={open} />)
          )}
        </SettingsCard>
      </SettingsSection>

      <SettingsCard>
        <SettingsAction label="New sandbox" actionLabel="New" disabled={!ready} onPress={() => open({ view: "create" })} />
      </SettingsCard>

      <Runs theme={theme} />
    </>
  );
}

function SandboxRow({ sandbox, open }: Pick<ViewProps, "open"> & { sandbox: Sandbox }) {
  const { name, project, status, tools, paseo } = sandbox;
  const logins = useLogins(sandbox);
  const hint = [
    `${statusLabels[status]} · project ${project} · Paseo: ${paseoLabels[paseo]}`,
    `Tools: ${tools.join(", ") || "none"} · Logins: ${loginsLabel(sandbox, logins)}`,
  ].join("\n");
  return <SettingsAction label={name} hint={hint} actionLabel="Details" onPress={() => open({ view: "detail", sandbox: name })} />;
}
