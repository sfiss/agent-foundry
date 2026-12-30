import type { PluginClientContext, PluginSidebarItemProps } from "@getpaseo/plugin/client";
import { SidebarRow } from "@getpaseo/plugin/client/ui";
import { SandboxesScreen } from "./client/sandboxes";
import { AfSettingsScreen } from "./client/settings";

function SandboxesItem({ currentScreen, openScreen }: PluginSidebarItemProps) {
  return (
    <SidebarRow
      icon="Boxes"
      active={currentScreen?.screenId === "sandboxes"}
      onPress={() => openScreen({ screenId: "sandboxes" })}
    />
  );
}

export default function contribute(client: PluginClientContext) {
  const removers = [
    client.addScreen({ id: "sandboxes", title: "Sandboxes", Component: SandboxesScreen }),
    client.addSidebarHeaderItem({ id: "sandboxes", title: "Sandboxes", Component: SandboxesItem }),
    client.addSettingsScreen({ id: "af", title: "af", icon: "Settings", Component: AfSettingsScreen }),
  ];
  return () => removers.forEach((remove) => remove());
}
