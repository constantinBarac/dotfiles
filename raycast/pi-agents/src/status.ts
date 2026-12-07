import { Color } from "@raycast/api";

export const STATUS_COLOR: Record<string, Color> = {
  working: Color.Green,
  blocked: Color.Orange,
  idle: Color.SecondaryText,
  done: Color.SecondaryText,
  unknown: Color.SecondaryText,
};

export function statusColor(status?: string): Color {
  return STATUS_COLOR[status ?? "unknown"] ?? Color.SecondaryText;
}
