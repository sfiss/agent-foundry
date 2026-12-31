import type { PluginScreenProps } from "@getpaseo/plugin/client";
import { ScrollView } from "@getpaseo/plugin/client/ui";
import { Create } from "./create";
import { Detail } from "./detail";
import { Overview } from "./overview";
import type { View } from "./view";

export function SandboxesScreen({ theme, layout, params, openScreen }: PluginScreenProps) {
  const open = (view: View) => openScreen({ screenId: "sandboxes", params: view });

  return (
    <ScrollView style={{ flex: 1, backgroundColor: theme.colors.surface0 }} contentContainerStyle={{ padding: layout.compact ? 16 : 24, gap: 24 }}>
      {params.view === "create" ? (
        <Create theme={theme} open={open} />
      ) : params.view === "detail" && params.sandbox ? (
        <Detail key={params.sandbox} name={params.sandbox} theme={theme} open={open} />
      ) : (
        <Overview theme={theme} open={open} />
      )}
    </ScrollView>
  );
}
