import { useRpc } from "@getpaseo/plugin/client";
import {
  type SettingsInputHandle,
  SettingsAction,
  SettingsCard,
  SettingsInput,
  SettingsRow,
  SettingsSection,
  SettingsSelect,
  SettingsSwitch,
} from "@getpaseo/plugin/client/ui";
import { useMutation, useQuery } from "@tanstack/react-query";
import { useRef, useState } from "react";
import { createSandbox, listFolders, modes, tools } from "../shared/sandboxes";
import { JobOutput } from "./runs";
import { BackRow, useConfig, type ViewProps } from "./view";

type Mode = (typeof modes)[number];
type Tool = (typeof tools)[number];

const sources: Record<Mode, { label: string; hint: string; placeholder: string }> = {
  local: {
    label: "Directory",
    hint: "On this host, mounted as the workdir. Type it, or choose it below. Relative paths and ~ start in your home folder.",
    placeholder: "~/src/my-project",
  },
  clone: {
    label: "Repository URL",
    hint: "Cloned inside the sandbox. A private GitHub repository needs af github-token <url> first.",
    placeholder: "https://github.com/owner/name.git",
  },
  empty: {
    label: "Name",
    hint: "The project's name. The sandbox starts with an empty workdir.",
    placeholder: "notes",
  },
};

export function Create({ theme, open }: ViewProps) {
  const create = useRpc(createSandbox);
  const [mode, setMode] = useState<Mode>("local");
  const [source, setSource] = useState("");
  const [name, setName] = useState("");
  const [project, setProject] = useState("");
  const [branch, setBranch] = useState("");
  const [selected, setSelected] = useState<Tool[]>(["claude", "codex"]);
  const config = useConfig();
  const sourceInput = useRef<SettingsInputHandle>(null);
  const choose = (path: string) => {
    sourceInput.current?.replaceText(path);
    setSource(path);
  };
  const start = useMutation({ mutationFn: create });

  const toggle = (tool: Tool, on: boolean) =>
    setSelected((current) => (on ? [...current, tool] : current.filter((t) => t !== tool)));

  return (
    <>
      <BackRow open={open} />
      <SettingsSection title="New sandbox">
        <SettingsCard>
          <SettingsRow
            label={config.data?.status === "ready" ? "af is set up" : "af is not set up"}
            hint={config.data?.status === "ready" ? config.data.afPath : config.data?.error ?? config.error?.message}
          />
          <SettingsSelect<Mode>
            label="Mode"
            value={mode}
            options={modes.map((m) => ({ label: m, value: m }))}
            onValueChange={(next) => {
              setMode(next);
              setSource("");
            }}
          />
          {/* A new key empties the field when the mode changes, as setSource does for its value. */}
          <SettingsInput
            key={mode}
            ref={sourceInput}
            label={sources[mode].label}
            hint={sources[mode].hint}
            placeholder={sources[mode].placeholder}
            onChangeText={setSource}
          />
          {mode === "clone" ? (
            <SettingsInput label="Branch" hint="Optional. Defaults to the repository's default branch." onChangeText={setBranch} />
          ) : null}
          <SettingsInput label="Sandbox name" hint="Optional. Defaults to the project's name." onChangeText={setName} />
          <SettingsInput
            label="Project"
            hint="Optional. Sandboxes of one project share its folder. Defaults to the directory's, repository's or given name."
            onChangeText={setProject}
          />
          {tools.map((tool) => (
            <SettingsSwitch key={tool} label={`With ${tool}`} value={selected.includes(tool)} onValueChange={(on) => toggle(tool, on)} />
          ))}
          <SettingsAction
            label="Run af create with paseo"
            error={start.error?.message}
            actionLabel={start.isPending ? "Starting…" : "Create"}
            disabled={start.isPending || !source.trim() || config.data?.status !== "ready"}
            onPress={() =>
              start.mutate({
                mode,
                source,
                name: name.trim() || undefined,
                project: project.trim() || undefined,
                branch: mode === "clone" ? branch.trim() || undefined : undefined,
                tools: tools.filter((t) => selected.includes(t)),
              })
            }
          />
        </SettingsCard>
      </SettingsSection>
      {mode === "local" ? <FolderPicker selected={source} onChoose={choose} /> : null}
      {start.data ? <JobOutput key={start.data.jobId} jobId={start.data.jobId} theme={theme} /> : null}
    </>
  );
}

// Browses this host's folders, starting in the home folder. A Git repository is chosen directly;
// another folder opens, and Use this folder chooses the one shown.
function FolderPicker({ selected, onChoose }: { selected: string; onChoose(path: string): void }) {
  const list = useRpc(listFolders);
  const [path, setPath] = useState<string>();
  const folders = useQuery({ queryKey: ["af", "folders", path ?? "~"], queryFn: () => list({ path }) });
  const shown = folders.data;

  return (
    <SettingsSection title="Choose the directory">
      <SettingsCard>
        {folders.error ? (
          <SettingsRow label="Cannot list this folder" error={folders.error.message} />
        ) : !shown ? (
          <SettingsRow label="Loading…" />
        ) : (
          <>
            <SettingsAction
              label={shown.path}
              hint={selected === shown.path ? "Chosen" : "The folder shown"}
              actionLabel="Use this folder"
              onPress={() => onChoose(shown.path)}
            />
            {shown.parent ? (
              <SettingsAction label=".." hint={shown.parent} actionLabel="Up" onPress={() => setPath(shown.parent ?? undefined)} />
            ) : null}
            {shown.folders.map((folder) =>
              folder.git ? (
                <SettingsAction
                  key={folder.path}
                  label={folder.name}
                  hint={selected === folder.path ? "Git repository, chosen" : "Git repository"}
                  actionLabel="Use"
                  onPress={() => onChoose(folder.path)}
                />
              ) : (
                <SettingsAction key={folder.path} label={folder.name} actionLabel="Open" onPress={() => setPath(folder.path)} />
              ),
            )}
            {shown.folders.length === 0 ? <SettingsRow label="No subfolders." /> : null}
            {shown.truncated ? <SettingsRow label={`Showing the first ${shown.folders.length}. Type the path above instead.`} /> : null}
          </>
        )}
      </SettingsCard>
    </SettingsSection>
  );
}
