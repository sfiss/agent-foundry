import type { PluginScreenProps } from "@getpaseo/plugin/client";
import { useRpc } from "@getpaseo/plugin/client";
import { SettingsAction, SettingsCard } from "@getpaseo/plugin/client/ui";
import { useQuery } from "@tanstack/react-query";
import { listSandboxes, readConfig, readLogins, type Sandbox } from "../shared/sandboxes";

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

export const paseoLabels: Record<Sandbox["paseo"], string> = {
  online: "Connected",
  offline: "Saved, not connected",
  none: "Not a host of this daemon",
  unknown: "Unknown",
};

export const loginLabels = { "signed-in": "signed in", "signed-out": "signed out", unknown: "status unknown" } as const;

// Asks only a running sandbox, since connecting would start a stopped one, and less often than the
// list, since each check connects to the sandbox.
export function useLogins({ name, status }: Sandbox) {
  const read = useRpc(readLogins);
  return useQuery({
    queryKey: ["af", "logins", name],
    queryFn: () => read({ name }),
    enabled: status === "running",
    refetchInterval: 60000,
  });
}

export function loginsLabel(sandbox: Sandbox, logins: ReturnType<typeof useLogins>): string {
  if (sandbox.status !== "running") return "Start the sandbox to check";
  if (logins.error) return `Cannot check: ${logins.error.message}`;
  if (!logins.data) return "Checking…";
  const entries = Object.entries(logins.data);
  if (entries.length === 0) return "No agents";
  return entries.map(([agent, state]) => `${agent} ${loginLabels[state]}`).join(", ");
}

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
