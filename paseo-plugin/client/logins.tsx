import { useRpc } from "@getpaseo/plugin/client";
import { ExternalLink, SettingsAction, SettingsCard, SettingsInput, SettingsRow, SettingsSection } from "@getpaseo/plugin/client/ui";
import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { useEffect, useState } from "react";
import { Text } from "react-native";
import { cancelLogin, loginAgents, readLogin, startLogin, submitLogin, type LoginAttempt, type LoginState, type LoginAgent } from "../shared/logins";
import type { Sandbox } from "../shared/sandboxes";
import { loginLabels, useLogins, type Theme } from "./view";

const agentLabels: Record<LoginAgent, string> = { claude: "Claude Code", codex: "Codex" };

export function LoginActions({ sandbox, disabled, onStart }: {
  sandbox: Sandbox;
  disabled: boolean;
  onStart(attempt: LoginAttempt): void;
}) {
  const logins = useLogins(sandbox);
  const start = useMutation({ mutationFn: useRpc(startLogin), onSuccess: onStart });
  const installed = loginAgents.filter((agent) => sandbox.tools.includes(agent));
  if (installed.length === 0) return null;
  return (
    <SettingsSection title="Agent sign-in">
      <SettingsCard>
        {installed.map((agent) => {
          const status = logins.data?.[agent];
          if (sandbox.status === "running" && status === "signed-in") {
            return <SettingsRow key={agent} label={agentLabels[agent]} hint={loginLabels[status]} />;
          }
          const starting = start.isPending && start.variables.agent === agent;
          return (
            <SettingsAction
              key={agent}
              label={agentLabels[agent]}
              hint={sandbox.status !== "running" ? "Start the sandbox to sign in"
                : logins.error ? "Could not check sign-in status"
                : status ? loginLabels[status] : "Checking…"}
              error={start.error && start.variables?.agent === agent ? start.error.message : undefined}
              actionLabel={starting ? "Opening…" : "Sign in"}
              disabled={disabled || start.isPending || sandbox.status !== "running" || status !== "signed-out"}
              onPress={() => start.mutate({ name: sandbox.name, agent })}
            />
          );
        })}
      </SettingsCard>
    </SettingsSection>
  );
}

function result(state: LoginState | undefined): string | undefined {
  switch (state?.status) {
    case "succeeded": return "Signed in.";
    case "failed": return "Sign-in failed. Try again or use the host terminal.";
    case "expired": return "Sign-in expired. Check the current sign-in status before trying again.";
    case "already-signed-in": return "This agent is already signed in.";
    case "missing": return "Agent CLI missing. Recreate the sandbox with this agent selected.";
    case "busy": return "Sign-in is already running for this agent in the sandbox.";
    case "unknown": return "Sign-in result unknown. The agent may still finish. Check the sign-in status before trying again.";
    case "cancelled": return "Sign-in cancelled.";
  }
}

export function LoginFlow({ attempt, theme, onClose }: { attempt: LoginAttempt; theme: Theme; onClose(): void }) {
  const queryClient = useQueryClient();
  const read = useRpc(readLogin);
  const submit = useRpc(submitLogin);
  const cancel = useMutation({ mutationFn: useRpc(cancelLogin), onSuccess: onClose });
  const { agent, name, id } = attempt;
  const login = useQuery({
    queryKey: ["af", "login", id],
    queryFn: () => read(attempt),
    gcTime: 0,
    refetchInterval: (query) => result(query.state.data) ? false : 1000,
  });
  const state = login.data;
  const detail = result(state);
  useEffect(() => {
    if (detail) void queryClient.invalidateQueries({ queryKey: ["af", "logins", name], refetchType: "all" });
  }, [detail, name, queryClient]);

  const [response, setResponse] = useState("");
  const [sending, setSending] = useState(false);
  const [error, setError] = useState<string>();
  const isCodex = agent === "codex";
  const canClose = !!detail || !!login.error || sending || state?.status === "finishing";
  const send = async () => {
    if (state?.status !== "ready" || sending) return;
    setSending(true);
    setError(undefined);
    try {
      await submit({ ...attempt, response: response.trim() });
      setResponse("");
      await login.refetch();
    } catch (error) {
      setError((error as Error).message);
    } finally {
      setSending(false);
    }
  };

  return (
    <SettingsSection title={`Sign in to ${agentLabels[agent]}`}>
      <SettingsCard>
        {detail ? (
          <SettingsRow label={detail} hint={state?.status === "succeeded" || state?.status === "already-signed-in" ? undefined : `Host terminal · af login ${name} ${agent}`} />
        ) : state?.status === "ready" && !sending ? (
          <>
            <SettingsRow label="Open the provider in your browser">
              <ExternalLink href={state.url} onError={() => setError("Could not open the sign-in link.")}>
                <Text style={{ color: theme.colors.accent }}>Open sign-in page</Text>
              </ExternalLink>
            </SettingsRow>
            <SettingsInput
              label={isCodex ? "Callback URL" : "Authorization code"}
              hint={isCodex
                ? "After signing in, the browser may show a connection error. Copy the full address from its address bar."
                : "Paste the code shown by Claude after signing in."}
              initialValue={response}
              secureTextEntry
              onChangeText={setResponse}
            />
            <SettingsAction label="Send to the agent" actionLabel="Submit" error={error ?? login.error?.message}
              disabled={!/^[!-~]{1,8192}$/.test(response.trim()) || cancel.isPending} onPress={() => void send()} />
          </>
        ) : (
          <SettingsRow label={sending || state?.status === "finishing" ? "Finishing sign-in…" : "Waiting for the agent…"}
            error={login.error?.message} />
        )}
        <SettingsAction label={canClose ? "Close sign-in" : "Cancel sign-in"} actionLabel={canClose ? "Close" : "Cancel"}
          disabled={cancel.isPending} error={cancel.error?.message} onPress={() => canClose ? onClose() : cancel.mutate(attempt)} />
      </SettingsCard>
    </SettingsSection>
  );
}
