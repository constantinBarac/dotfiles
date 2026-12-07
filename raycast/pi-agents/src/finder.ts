import { getSelectedFinderItems } from "@raycast/api";
import * as fs from "fs";
import * as path from "path";

/** Selected Finder folder (or a file's parent), if Finder is frontmost with a selection. */
export async function cwdFromFinder(): Promise<string | null> {
  try {
    const items = await getSelectedFinderItems();
    if (!items.length) return null;
    const p = items[0].path;
    return fs.statSync(p).isDirectory() ? p : path.dirname(p);
  } catch {
    return null; // Finder not frontmost or selection unreadable
  }
}
