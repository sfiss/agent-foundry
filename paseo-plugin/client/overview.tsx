import { ScrollView, SettingsAction, SettingsCard, SettingsRow, SettingsSection } from "@getpaseo/plugin/client/ui";
import { Pressable, Text, View } from "react-native";
import { Runs } from "./runs";
import type { Sandbox } from "../shared/sandboxes";
import { loginLabels, loginsLabel, paseoLabels, statusLabels, useConfig, useLogins, useSandboxes, type ViewProps } from "./view";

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
            <SandboxTable sandboxes={sandboxes.data} theme={theme} open={open} />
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

type Cell = { text: string; color?: string };

// Fixed widths keep the columns aligned; the table scrolls sideways on narrow screens.
const columns = [
  { title: "Sandbox", width: 170 },
  { title: "Status", width: 90 },
  { title: "Project", width: 120 },
  { title: "Paseo", width: 170 },
  { title: "Tools", width: 160 },
  { title: "Logins", width: 190 },
] as const;

function SandboxTable({ sandboxes, theme, open }: ViewProps & { sandboxes: Sandbox[] }) {
  const size = theme.fontSize?.sm ?? 13;
  return (
    <ScrollView horizontal>
      <View>
        <View style={{ flexDirection: "row", paddingVertical: 8, borderBottomWidth: 1, borderColor: theme.colors.border }}>
          {columns.map(({ title, width }) => (
            <Text key={title} style={{ width, paddingHorizontal: 12, fontSize: size, color: theme.colors.foregroundMuted }}>
              {title}
            </Text>
          ))}
        </View>
        {sandboxes.map((sandbox) => (
          <SandboxRow key={sandbox.name} sandbox={sandbox} theme={theme} open={open} size={size} />
        ))}
      </View>
    </ScrollView>
  );
}

function SandboxRow({ sandbox, theme, open, size }: ViewProps & { sandbox: Sandbox; size: number }) {
  const { name, project, status, tools, paseo } = sandbox;
  const { colors } = theme;
  const logins = useLogins(sandbox);
  const loginColors = { "signed-in": colors.statusSuccess, "signed-out": colors.statusWarning, unknown: colors.foregroundMuted };
  const loginCells: Cell[] =
    status === "running" && logins.data && Object.keys(logins.data).length
      ? Object.entries(logins.data).map(([agent, state]) => ({ text: `${agent} ${loginLabels[state]}`, color: loginColors[state] }))
      : [{ text: loginsLabel(sandbox, logins), color: colors.foregroundMuted }];
  const cells: Cell[][] = [
    [{ text: name, color: colors.accent }],
    [{ text: statusLabels[status], color: status === "running" ? colors.statusSuccess : status === "missing" ? colors.statusDanger : colors.foregroundMuted }],
    [{ text: project }],
    [{ text: paseoLabels[paseo], color: paseo === "online" ? colors.statusSuccess : paseo === "offline" ? colors.statusWarning : colors.foregroundMuted }],
    tools.length ? tools.map((tool) => ({ text: tool })) : [{ text: "None", color: colors.foregroundMuted }],
    loginCells,
  ];
  return (
    <Pressable
      accessibilityRole="button"
      accessibilityLabel={`Details of ${name}`}
      onPress={() => open({ view: "detail", sandbox: name })}
      style={({ pressed }) => ({
        flexDirection: "row",
        paddingVertical: 10,
        borderBottomWidth: 1,
        borderColor: colors.border,
        backgroundColor: pressed ? colors.surface2 : "transparent",
      })}
    >
      {cells.map((lines, index) => (
        <View key={columns[index].title} style={{ width: columns[index].width, paddingHorizontal: 12, gap: 2 }}>
          {lines.map(({ text, color }) => (
            <Text key={text} style={{ fontSize: size, color: color ?? colors.foreground }}>
              {text}
            </Text>
          ))}
        </View>
      ))}
    </Pressable>
  );
}
