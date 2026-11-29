// Walk a runtime closure over narinfo files from a binary cache.
// Same code runs in Node and the browser (fetch only).

const CACHE = "https://cache.nixos.org";

/** @typedef {{ storePath: string, url: string, compression: string, fileSize: number, narSize: number, narHash: string, references: string[], sigs: string[] }} NarInfo */

/** @param {string} text @returns {Record<string, string>} */
const fields = (text) =>
  Object.fromEntries(
    text
      .split("\n")
      .filter((l) => l.includes(": "))
      .map((l) => [l.slice(0, l.indexOf(": ")), l.slice(l.indexOf(": ") + 2)]),
  );

/** @param {string} hash @returns {Promise<NarInfo>} */
export async function narinfo(hash, cache = CACHE) {
  const res = await fetch(`${cache}/${hash}.narinfo`);
  if (!res.ok) throw new Error(`narinfo ${hash}: HTTP ${res.status}`);
  const f = fields(await res.text());
  return {
    storePath: f.StorePath,
    url: `${cache}/${f.URL}`,
    compression: f.Compression,
    fileSize: Number(f.FileSize),
    narSize: Number(f.NarSize),
    narHash: f.NarHash,
    references: (f.References ?? "").split(" ").filter(Boolean),
    sigs: Object.entries(f)
      .filter(([k]) => k === "Sig")
      .map(([, v]) => v),
  };
}

const hashOf = (p) => p.replace(/^\/nix\/store\//, "").slice(0, 32);

/** @param {string[]} roots store paths @returns {Promise<NarInfo[]>} */
export async function closure(roots, cache = CACHE) {
  const seen = new Map();
  let frontier = roots.map(hashOf);
  while (frontier.length) {
    const infos = await Promise.all(frontier.filter((h) => !seen.has(h)).map((h) => narinfo(h, cache)));
    infos.forEach((i) => seen.set(hashOf(i.storePath), i));
    frontier = [...new Set(infos.flatMap((i) => i.references.map((r) => r.slice(0, 32))))].filter((h) => !seen.has(h));
  }
  return [...seen.values()];
}
