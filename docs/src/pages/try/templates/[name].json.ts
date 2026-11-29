// /try/templates/<name>.json: one starter template directory, mounted writable at /w.
import { join } from "node:path";
import { fileTree, repoRoot, tryTemplates } from "../../../scripts/try-tree";

export const getStaticPaths = () => tryTemplates().map((name) => ({ params: { name } }));

export function GET({ params }: { params: { name: string } }) {
  return new Response(JSON.stringify(fileTree(join(repoRoot, "templates", params.name), () => true)), { headers: { "content-type": "application/json" } });
}
