import { Clipboard, Toast, showToast } from "@raycast/api";

/**
 * Failure toast instead of a HUD: a HUD is gone in two seconds and cannot be
 * copied, which is the wrong shape for a herdr error the user has to act on.
 */
export async function showFailure(title: string, message?: string): Promise<void> {
  const toast = await showToast({
    style: Toast.Style.Failure,
    title,
    message: message ? message.slice(0, 300) : undefined,
  });
  if (message) {
    toast.primaryAction = {
      title: "Copy Error",
      onAction: () => Clipboard.copy(`${title}\n${message}`),
    };
  }
}
