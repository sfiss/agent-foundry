import type { PluginScreenProps } from "@getpaseo/plugin/client";
import { useRpc } from "@getpaseo/plugin/client";
import { SettingsAction, SettingsCard } from "@getpaseo/plugin/client/ui";
import { useQuery } from "@tanstack/react-query";
import { listSandboxes, readConfig, type Sandbox } from "../shared/sandboxes";

export type Theme = PluginScreenProps["theme"];

// The Sandboxes screen's views, as the params in its URL.
export type View = { view: "overview" } | { view: "create" } | { view: "detail"; sandbox: string };

export interface ViewProps {
  theme: Theme;
  open(view: View): void;
}

export const statusLabels: Record<Sandbox["status"], string> = {
  running: "Running",
  stopped: "Stopped",
  missing: "Missing, only its Paseo host is left",
  unknown: "Unknown",
};

export function useConfig() {
  const read = useRpc(readConfig);
  return useQuery({ queryKey: ["af", "config"], queryFn: () => read({}), refetchInterval: 10000 });
}

export function useSandboxes() {
  const list = useRpc(listSandboxes);
  return useQuery({ queryKey: ["af", "sandboxes"], queryFn: () => list({}), refetchInterval: 10000 });
}

export function BackRow({ open }: Pick<ViewProps, "open">) {
  return (
    <SettingsCard>
      <SettingsAction label="All sandboxes" actionLabel="Back" onPress={() => open({ view: "overview" })} />
    </SettingsCard>
  );
}
