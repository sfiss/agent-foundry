import { SettingsAction, SettingsCard, SettingsRow, SettingsSection } from "@getpaseo/plugin/client/ui";
import { Runs } from "./runs";
import { statusLabels, useConfig, useSandboxes, type ViewProps } from "./view";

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
            sandboxes.data.map(({ name, project, status }) => (
              <SettingsAction
                key={name}
                label={name}
                hint={`${statusLabels[status]} · ${project}`}
                actionLabel="Details"
                onPress={() => open({ view: "detail", sandbox: name })}
              />
            ))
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
