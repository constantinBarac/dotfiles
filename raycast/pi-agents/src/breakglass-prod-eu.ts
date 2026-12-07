import type { LaunchProps } from "@raycast/api";
import { breakglassEuScript } from "./paths.ts";
import { requestBreakglass } from "./breakglass-run.ts";

interface Arguments {
  justification: string;
}

export default async function Command(props: LaunchProps<{ arguments: Arguments }>) {
  await requestBreakglass(breakglassEuScript(), props.arguments.justification);
}
