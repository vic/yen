// File trees for the "Try it" guest, read from the repository at build time.
import { readdirSync, readFileSync, statSync } from "node:fs";
import { join } from "node:path";

/** A directory as nested objects: a file is its text, a directory an object. */
export type Tree = { [name: string]: string | Tree };

/** The repository root: `pnpm build` runs in docs/. */
export const repoRoot = join(process.cwd(), "..");

/** The files under `dir` that `keep` accepts (default: `.nix`), as a Tree; empty directories are left out. */
export function fileTree(dir: string, keep = (name: string) => name.endsWith(".nix")): Tree {
  const tree: Tree = {};
  for (const name of readdirSync(dir).sort()) {
    const path = join(dir, name);
    if (name === "node_modules") continue;
    if (statSync(path).isDirectory()) {
      const sub = fileTree(path, keep);
      if (Object.keys(sub).length) tree[name] = sub;
    } else if (keep(name)) tree[name] = readFileSync(path, "utf8");
  }
  return tree;
}

export const examplesDir = join(repoRoot, "docs/examples");

/** Names of the docs pages that have an example directory. */
export const pageNames = (): string[] => readdirSync(examplesDir).filter((n) => statSync(join(examplesDir, n)).isDirectory());

/** The starter templates the "Try it" guest evaluates (keys of `start.templates` in public/try/pins.json, from ../try/default.nix). */
export const tryTemplates = (): string[] => Object.keys(JSON.parse(readFileSync(join(repoRoot, "docs/public/try/pins.json"), "utf8")).start.templates);
