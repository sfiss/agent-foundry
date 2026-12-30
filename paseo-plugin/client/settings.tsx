import { useSettings } from "@getpaseo/plugin/client";
import {
  Loading,
  SettingsAction,
  SettingsCard,
  SettingsInput,
  SettingsSection,
  useToast,
} from "@getpaseo/plugin/client/ui";
import { useState } from "react";
import { afSettings } from "../shared/sandboxes";

export function AfSettingsScreen() {
  const settings = useSettings(afSettings);
  const toast = useToast();
  const [draft, setDraft] = useState<Partial<typeof afSettings.schema._output>>({});

  if (settings.status === "loading") return <Loading />;
  const saved = settings.status === "ready" ? settings.values : { afPath: "", launchDir: "", path: "" };
  const values = { ...saved, ...draft };
  const revision = settings.status === "error" ? undefined : settings.revision;

  async function save() {
    if (revision === undefined) return;
    if (await settings.save(values, revision)) {
      setDraft({});
      toast.show("Settings saved", { variant: "success" });
    }
  }

  return (
    <SettingsSection title="Run af on this host">
      <SettingsCard>
        <SettingsInput
          label="af path"
          hint="Absolute path to bin/af in an AgentFoundry checkout."
          initialValue={saved.afPath}
          placeholder="/path/to/agent-foundry/bin/af"
          onChangeText={(afPath) => setDraft((d) => ({ ...d, afPath }))}
        />
        <SettingsInput
          label="Launch directory"
          hint="af runs here and creates af-mounts/ in it. Relative project paths start here."
          initialValue={saved.launchDir}
          placeholder="/path/to/projects"
          onChangeText={(launchDir) => setDraft((d) => ({ ...d, launchDir }))}
        />
        <SettingsInput
          label="PATH for af"
          hint="Must reach sbx, jq, git and paseo. Empty keeps the daemon's PATH."
          initialValue={saved.path}
          placeholder="/usr/local/bin:/opt/homebrew/bin:/usr/bin:/bin"
          onChangeText={(path) => setDraft((d) => ({ ...d, path }))}
        />
        <SettingsAction
          label="Save"
          error={settings.saveError ?? (settings.status === "invalid" || settings.status === "error" ? String(settings.error) : undefined)}
          actionLabel={settings.saving ? "Saving…" : "Save"}
          disabled={settings.saving || revision === undefined}
          onPress={save}
        />
      </SettingsCard>
    </SettingsSection>
  );
}
