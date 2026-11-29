// /try/yen.json: the Yen sources the guest mounts read-only at /yen.
import { readFileSync } from "node:fs";
import { join } from "node:path";
import { fileTree, repoRoot } from "../../scripts/try-tree";

const at = (path: string) => join(repoRoot, path);

export function GET() {
  const tree = {
    "default.nix": readFileSync(at("default.nix"), "utf8"),
    lib: fileTree(at("lib")),
    std: fileTree(at("std")),
    agent: fileTree(at("agent")),
    templates: fileTree(at("templates")),
    docs: { modules: fileTree(at("docs/modules")), "try.nix": readFileSync(at("docs/try.nix"), "utf8") },
  };
  return new Response(JSON.stringify(tree), { headers: { "content-type": "application/json" } });
}
