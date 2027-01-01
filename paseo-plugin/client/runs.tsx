import { useRpc, useSubscription } from "@getpaseo/plugin/client";
import { SettingsCard, SettingsRow, SettingsSection } from "@getpaseo/plugin/client/ui";
import { useQuery, useQueryClient } from "@tanstack/react-query";
import { useEffect, useState } from "react";
import { Platform, Pressable, Text, View } from "react-native";
import { listJobs, watchJob, type JobSummary } from "../shared/sandboxes";
import type { Theme } from "./view";

const mono = Platform.select({ ios: "Menlo", android: "monospace", default: "monospace" });

export function Runs({ theme }: { theme: Theme }) {
  const list = useRpc(listJobs);
  const [jobId, setJobId] = useState<string>();
  const jobs = useQuery({ queryKey: ["af", "jobs"], queryFn: () => list({}), refetchInterval: 5000 });

  return (
    <>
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
    </>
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

// Streams a job's output. When af exits, refreshes the sandboxes and jobs.
export function JobOutput({ jobId, theme, onExit }: { jobId: string; theme: Theme; onExit?(): void }) {
  const queryClient = useQueryClient();
  const [text, setText] = useState("");
  const [result, setResult] = useState<string>();
  const subscription = useSubscription(watchJob, { jobId }, (event) => {
    if (event.type === "output") {
      setText((current) => current + event.text);
      return;
    }
    setResult(event.detail);
    void queryClient.invalidateQueries({ queryKey: ["af"] });
    onExit?.();
  });
  // A job the plugin forgot, after a reload, never reports its exit.
  useEffect(() => {
    if (subscription.status === "error") onExit?.();
  }, [subscription.status]);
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
