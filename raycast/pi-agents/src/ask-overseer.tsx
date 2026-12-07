import { Detail } from "@raycast/api";
import type { LaunchProps } from "@raycast/api";
import { useEffect, useState } from "react";
import { askOverseer } from "./overseer.ts";

interface State {
  markdown: string;
  isLoading: boolean;
}

export default function Command(props: LaunchProps<{ arguments: { question: string } }>) {
  const question = props.arguments.question.trim();
  const [state, setState] = useState<State>({ markdown: "Asking overseer…", isLoading: true });

  useEffect(() => {
    if (!question) {
      setState({ markdown: "## Empty question", isLoading: false });
      return;
    }
    let cancelled = false;
    askOverseer(question)
      .then((result) => {
        if (cancelled) return;
        if ("answer" in result) {
          setState({ markdown: result.answer, isLoading: false });
        } else {
          setState({ markdown: `**Error:** ${result.error}`, isLoading: false });
        }
      })
      .catch((err) => {
        // Last line of defense: askOverseer is designed never to reject, but a
        // rejection here must not strand the view on "Asking overseer…" forever.
        if (cancelled) return;
        const message = err instanceof Error ? err.message : String(err);
        setState({ markdown: `**Error:** ${message}`, isLoading: false });
      });
    return () => {
      cancelled = true;
    };
  }, []);

  return <Detail isLoading={state.isLoading} markdown={state.markdown} navigationTitle={question || "Ask Overseer"} />;
}
