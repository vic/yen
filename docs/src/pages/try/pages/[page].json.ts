// /try/pages/<page>.json: one docs page directory (page.nix and its _files), mounted writable at /w.
import { join } from "node:path";
import { examplesDir, fileTree, pageNames } from "../../../scripts/try-tree";

export const getStaticPaths = () => pageNames().map((page) => ({ params: { page } }));

export function GET({ params }: { params: { page: string } }) {
  return new Response(JSON.stringify(fileTree(join(examplesDir, params.page), () => true)), { headers: { "content-type": "application/json" } });
}
