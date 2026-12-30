import type { PluginScreenProps } from "@getpaseo/plugin/client";
import { useRpc, useSubscription } from "@getpaseo/plugin/client";
import {
  ScrollView,
  SettingsAction,
  SettingsCard,
  SettingsInput,
  SettingsRow,
  SettingsSection,
  SettingsSelect,
  SettingsSwitch,
} from "@getpaseo/plugin/client/ui";
import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { useState } from "react";
import { Platform, Pressable, Text, View } from "react-native";
import { createSandbox, listJobs, modes, readConfig, tools, watchJob, type JobSummary } from "../shared/sandboxes";

type Mode = (typeof modes)[number];
type Tool = (typeof tools)[number];
type Theme = PluginScreenProps["theme"];

const mono = Platform.select({ ios: "Menlo", android: "monospace", default: "monospace" });

export function SandboxesScreen({ theme, layout }: PluginScreenProps) {
  const queryClient = useQueryClient();
  const create = useRpc(createSandbox);
  const list = useRpc(listJobs);
  const read = useRpc(readConfig);
  const [project, setProject] = useState("");
  const [mode, setMode] = useState<Mode>("collaboration");
  const [selected, setSelected] = useState<Tool[]>(["claude", "codex"]);
  const [jobId, setJobId] = useState<string>();

  const config = useQuery({ queryKey: ["af", "config"], queryFn: () => read({}), refetchInterval: 10000 });
  const jobs = useQuery({ queryKey: ["af", "jobs"], queryFn: () => list({}), refetchInterval: 5000 });
  const start = useMutation({
    mutationFn: create,
    onSuccess: ({ jobId }) => {
      setJobId(jobId);
      void queryClient.invalidateQueries({ queryKey: ["af", "jobs"] });
    },
  });

  const toggle = (tool: Tool, on: boolean) =>
    setSelected((current) => (on ? [...current, tool] : current.filter((t) => t !== tool)));

  return (
    <ScrollView style={{ flex: 1, backgroundColor: theme.colors.surface0 }} contentContainerStyle={{ padding: layout.compact ? 16 : 24, gap: 24 }}>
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

      <SettingsSection title="Runs">
        <SettingsCard>
          {jobs.data?.length ? (
            jobs.data.map((job) => <JobRow key={job.id} job={job} theme={theme} active={job.id === jobId} onPress={() => setJobId(job.id)} />)
          ) : (
            <SettingsRow label={jobs.error ? jobs.error.message : "No runs since the plugin started."} />
          )}
        </SettingsCard>
      </SettingsSection>

      {jobId ? <JobOutput key={jobId} jobId={jobId} theme={theme} /> : null}
    </ScrollView>
  );
}

function JobRow({ job, theme, active, onPress }: { job: JobSummary; theme: Theme; active: boolean; onPress(): void }) {
  return (
    <Pressable accessibilityRole="button" onPress={onPress}>
      <SettingsRow label={job.command} hint={`${job.status} · ${new Date(job.startedAt).toLocaleString()}`}>
        <Text style={{ color: active ? theme.colors.accent : theme.colors.foregroundMuted }}>{active ? "Shown" : "Show"}</Text>
      </SettingsRow>
    </Pressable>
  );
}

function JobOutput({ jobId, theme }: { jobId: string; theme: Theme }) {
  const [text, setText] = useState("");
  const [result, setResult] = useState<string>();
  const subscription = useSubscription(watchJob, { jobId }, (event) => {
    if (event.type === "output") setText((current) => current + event.text);
    else setResult(event.detail);
  });
  const status =
    subscription.status === "error" ? subscription.error.message : result ?? (subscription.status === "live" ? "Running…" : "Connecting…");

  return (
    <SettingsSection title="Output">
      <View style={{ gap: 8 }}>
        <Text style={{ color: theme.colors.foregroundMuted }}>{status}</Text>
        <Text selectable style={{ color: theme.colors.foreground, fontFamily: mono, fontSize: 12 }}>
          {text}
        </Text>
      </View>
    </SettingsSection>
  );
}
