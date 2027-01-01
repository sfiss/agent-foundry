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
import { createArgs, createSandbox, listDirs, modes, tools, type CreateInput } from "../shared/sandboxes";
import { JobOutput } from "./runs";
import { BackRow, useConfig, type ViewProps } from "./view";

type Mode = (typeof modes)[number];
type Tool = (typeof tools)[number];

const modeOptions: { label: string; value: Mode }[] = [
  { label: "local: mount one of your projects", value: "local" },
  { label: "clone: clone a repository inside the sandbox", value: "clone" },
  { label: "empty: start without a repository", value: "empty" },
];

const toolHints: Record<Tool, string> = {
  claude: "Claude Code CLI. Sign in afterwards on this host with: af login <sandbox> claude",
  codex: "Codex CLI. Sign in afterwards on this host with: af login <sandbox> codex",
  vscode: "What VS Code needs to connect over Remote SSH",
};

// Quotes an argument for the command preview, as a shell would need it.
function quote(arg: string): string {
  return /^[\w@%+=:,./-]+$/.test(arg) ? arg : `'${arg.replace(/'/g, `'\\''`)}'`;
}

export function Create({ theme, open }: ViewProps) {
  const create = useRpc(createSandbox);
  const list = useRpc(listDirs);
  const config = useConfig();
  const dirs = useQuery({ queryKey: ["af", "dirs"], queryFn: () => list({}) });
  const [mode, setMode] = useState<Mode>("local");
  const [source, setSource] = useState("");
  const [name, setName] = useState("");
  const [project, setProject] = useState("");
  const [branch, setBranch] = useState("");
  const [selected, setSelected] = useState<Tool[]>(["claude", "codex"]);
  const sourceInput = useRef<SettingsInputHandle>(null);
  const start = useMutation({ mutationFn: create });

  const projects = dirs.data?.projects;
  const typed = source.trim();
  // In local mode the field names a subfolder of the projects folder; the server checks it again.
  const chosen = dirs.data?.dirs.find((dir) => dir.name === typed);
  const input: CreateInput = {
    mode,
    source: typed,
    name: name.trim() || undefined,
    project: project.trim() || undefined,
    branch: mode === "clone" ? branch.trim() || undefined : undefined,
    tools: tools.filter((t) => selected.includes(t)),
  };
  const ready = config.data?.status === "ready" && typed !== "" && (mode !== "local" || chosen !== undefined);
  const command = typed ? `af ${createArgs(input, chosen?.path ?? `${projects}/${typed}`).map(quote).join(" ")}` : undefined;

  const choose = (dirName: string) => {
    sourceInput.current?.replaceText(dirName);
    setSource(dirName);
  };
  const toggle = (tool: Tool, on: boolean) =>
    setSelected((current) => (on ? [...current, tool] : current.filter((t) => t !== tool)));

  const sourceField = {
    local: {
      label: "Project folder",
      hint: dirs.error
        ? `Cannot list your projects folder: ${dirs.error.message}`
        : !dirs.data
          ? "Loading your projects folder…"
          : projects
            ? `Your projects folder is ${projects}. Choose a subfolder to mount as the workdir; matching folders are listed below.`
            : "No projects folder is set. Run on this host: af setup --projects <dir>",
      placeholder: "my-project",
      error: typed && dirs.data && !chosen ? `Not a folder in ${projects ?? "your projects folder"}` : undefined,
    },
    clone: {
      label: "Repository URL",
      hint: "Cloned inside the sandbox into a workdir in afmounts. A private GitHub repository needs a token first: af github-token <url>",
      placeholder: "https://github.com/owner/name.git",
      error: undefined,
    },
    empty: {
      label: "Name",
      hint: "The project's name. The sandbox starts with an empty workdir, for research or planning.",
      placeholder: "notes",
      error: undefined,
    },
  }[mode];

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
            hint="Where the sandbox's checkout, the workdir, comes from. Every mode has the same layout in the sandbox."
            value={mode}
            options={modeOptions}
            onValueChange={(next) => {
              setMode(next);
              setSource("");
            }}
          />
          {/* A new key empties the field when the mode changes, as setSource does for its value. */}
          <SettingsInput
            key={mode}
            ref={sourceInput}
            label={sourceField.label}
            hint={sourceField.hint}
            placeholder={sourceField.placeholder}
            error={sourceField.error}
            onChangeText={setSource}
          />
          {mode === "clone" ? (
            <SettingsInput
              label="Branch"
              hint="Optional. The branch to clone. Defaults to the repository's default branch."
              onChangeText={setBranch}
            />
          ) : null}
          <SettingsInput
            label="Sandbox name"
            hint="Optional. Lowercase letters, digits and hyphens. Defaults to the project name; give another to add a second sandbox to a project."
            onChangeText={setName}
          />
          <SettingsInput
            label="Project"
            hint="Optional. Sandboxes with the same project share ~/workspace/shared for handoffs and plans. Defaults to the folder's, repository's or given name."
            onChangeText={setProject}
          />
          {tools.map((tool) => (
            <SettingsSwitch
              key={tool}
              label={`With ${tool}`}
              hint={toolHints[tool]}
              value={selected.includes(tool)}
              onValueChange={(on) => toggle(tool, on)}
            />
          ))}
          <SettingsRow
            label="With paseo, always"
            hint="Every sandbox created here runs a Paseo daemon, so it appears in this app as a host with its checkout as a project."
          />
          <SettingsRow label="Command" hint={command ?? "Fill in the fields above to see the af command this runs."} />
          <SettingsAction
            label="Create the sandbox"
            hint="Runs the command above on this host; its output appears below. The first run builds the kits, which takes a few minutes."
            error={start.error?.message}
            actionLabel={start.isPending ? "Starting…" : "Create"}
            disabled={start.isPending || !ready}
            onPress={() => start.mutate(input)}
          />
        </SettingsCard>
      </SettingsSection>
      {mode === "local" && projects ? <Matches projects={projects} dirs={dirs.data?.dirs ?? []} typed={typed} onChoose={choose} /> : null}
      {start.data ? <JobOutput key={start.data.jobId} jobId={start.data.jobId} theme={theme} /> : null}
    </>
  );
}

interface MatchesProps {
  projects: string;
  dirs: { name: string; path: string; git: boolean }[];
  typed: string;
  onChoose(name: string): void;
}

// The projects folder's subfolders whose name contains what is typed, all of them while the field is empty.
function Matches({ projects, dirs, typed, onChoose }: MatchesProps) {
  const needle = typed.toLowerCase();
  const matches = dirs.filter((dir) => dir.name.toLowerCase().includes(needle));

  return (
    <SettingsSection title={`Folders in ${projects}`}>
      <SettingsCard>
        {dirs.length === 0 ? (
          <SettingsRow label="This folder has no subfolders." />
        ) : matches.length === 0 ? (
          <SettingsRow label={`No folder matches “${typed}”.`} />
        ) : (
          matches.map((dir) => (
            <SettingsAction
              key={dir.path}
              label={dir.name}
              hint={`${dir.git ? "Git repository" : "Folder, not a Git repository"}${dir.name === typed ? ". Chosen: mounts " + dir.path : ""}`}
              actionLabel="Use"
              onPress={() => onChoose(dir.name)}
            />
          ))
        )}
      </SettingsCard>
    </SettingsSection>
  );
}
