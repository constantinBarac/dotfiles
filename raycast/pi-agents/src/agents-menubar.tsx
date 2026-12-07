import { Icon, MenuBarExtra } from "@raycast/api";
import { useEffect, useState } from "react";
import { attachAgent, listAgents } from "./backend.ts";
import type { AgentEntry } from "./backend.ts";
import { statusColor } from "./status.ts";

export default function Command() {
  const [agents, setAgents] = useState<AgentEntry[]>([]);
  const [failed, setFailed] = useState(false);

  useEffect(() => {
    const load = () =>
      listAgents()
        .then((list) => {
          setAgents(list);
          setFailed(false);
        })
        .catch(() => setFailed(true));
    load();
    const timer = setInterval(load, 10_000);
    return () => clearInterval(timer);
  }, []);

  const blocked = agents.filter((a) => a.status === "blocked").length;
  const title = failed ? "!" : `π ${agents.length}${blocked ? ` ⚑${blocked}` : ""}`;

  return (
    <MenuBarExtra icon="icon.png" title={title} tooltip="Running pi agents (⚑ = blocked on input)">
      {agents.length === 0 && !failed ? (
        <MenuBarExtra.Item title="No running pi agents" />
      ) : (
        agents.map((a) => (
          <MenuBarExtra.Item
            key={a.id}
            icon={{ source: Icon.Bolt, tintColor: statusColor(a.status) }}
            title={a.title}
            subtitle={a.status}
            onAction={() => attachAgent(a)}
          />
        ))
      )}
    </MenuBarExtra>
  );
}
