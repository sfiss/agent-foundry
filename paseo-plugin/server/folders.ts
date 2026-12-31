import { existsSync } from "node:fs";
import { readdir, stat } from "node:fs/promises";
import { homedir } from "node:os";
import { dirname, join, resolve } from "node:path";

const maxFolders = 300;

// af runs without a shell, so expand a leading ~ as a shell would.
export function expandHome(path: string): string {
  return path === "~" || path.startsWith("~/") ? homedir() + path.slice(1) : path;
}

// Lists a folder's visible subfolders by name, following symlinks, and marks Git repositories.
export async function listFolders({ path }: { path?: string }) {
  const dir = resolve(homedir(), expandHome(path?.trim() || "~"));
  let entries;
  try {
    entries = await readdir(dir, { withFileTypes: true });
  } catch (error) {
    throw new Error(`Cannot list ${dir}: ${(error as Error).message}`);
  }
  const folders: { name: string; path: string; git: boolean }[] = [];
  for (const entry of entries) {
    if (entry.name.startsWith(".")) continue;
    const full = join(dir, entry.name);
    const isFolder = entry.isDirectory() || (entry.isSymbolicLink() && (await stat(full).then((s) => s.isDirectory(), () => false)));
    if (isFolder) folders.push({ name: entry.name, path: full, git: existsSync(join(full, ".git")) });
  }
  folders.sort((a, b) => a.name.localeCompare(b.name));
  return {
    path: dir,
    parent: dirname(dir) === dir ? null : dirname(dir),
    folders: folders.slice(0, maxFolders),
    truncated: folders.length > maxFolders,
  };
}
