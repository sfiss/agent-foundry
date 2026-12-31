import { useRpc } from "@getpaseo/plugin/client";
import {
  SettingsAction,
  SettingsCard,
  SettingsInput,
  SettingsRow,
  SettingsSection,
  SettingsSelect,
  SettingsSwitch,
} from "@getpaseo/plugin/client/ui";
import { useMutation } from "@tanstack/react-query";
import { useState } from "react";
import { createSandbox, modes, tools } from "../shared/sandboxes";
import { JobOutput } from "./runs";
import { BackRow, useConfig, type ViewProps } from "./view";

type Mode = (typeof modes)[number];
type Tool = (typeof tools)[number];

export function Create({ theme, open }: ViewProps) {
  const create = useRpc(createSandbox);
  const [project, setProject] = useState("");
  const [mode, setMode] = useState<Mode>("collaboration");
  const [selected, setSelected] = useState<Tool[]>(["claude", "codex"]);
  const config = useConfig();
  const start = useMutation({ mutationFn: create });

  const toggle = (tool: Tool, on: boolean) =>
    setSelected((current) => (on ? [...current, tool] : current.filter((t) => t !== tool)));

  return (
    <>
      <BackRow open={open} />
      <SettingsSection title="New sandbox">
        <SettingsCard>
          <SettingsRow
            label={config.data?.status === "ready" ? `af runs in ${config.data.launchDir}` : "af is not set up"}
            hint={config.data?.status === "ready" ? config.data.afPath : config.data?.error ?? config.error?.message}
          />
          <SettingsInput
            label="Project directory"
            hint="On this host. Relative paths start where af runs."
            placeholder="my-project"
            onChangeText={setProject}
          />
          <SettingsSelect<Mode>
            label="Mode"
            value={mode}
            options={modes.map((m) => ({ label: m, value: m }))}
            onValueChange={setMode}
          />
          {tools.map((tool) => (
            <SettingsSwitch key={tool} label={`With ${tool}`} value={selected.includes(tool)} onValueChange={(on) => toggle(tool, on)} />
          ))}
          <SettingsAction
            label="Run af with paseo"
            error={start.error?.message}
            actionLabel={start.isPending ? "Starting…" : "Create"}
            disabled={start.isPending || !project.trim() || config.data?.status !== "ready"}
            onPress={() => start.mutate({ project, mode, tools: tools.filter((t) => selected.includes(t)) })}
          />
        </SettingsCard>
      </SettingsSection>
      {start.data ? <JobOutput key={start.data.jobId} jobId={start.data.jobId} theme={theme} /> : null}
    </>
  );
}
