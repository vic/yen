// A read-only /nix/store Fs that fetches each store path on first touch.
import { verifyNar, verifySig, unpack } from "./nar.mjs";

const top = (path) => path.split("/")[1];

/**
 * @param {import("./closure.mjs").NarInfo[]} infos the closure
 * @param {{ MemoryFs: any, decompress: (b: Uint8Array) => Uint8Array, keys: Map<string, CryptoKey>, onPath?: (info: any, ms: number) => void }} deps
 */
export function lazyStore(infos, { MemoryFs, decompress, keys, onPath = () => {} }) {
  const byName = new Map(infos.map((i) => [i.storePath.slice("/nix/store/".length), i]));
  const mem = new MemoryFs();
  const loading = new Map();

  const load = (name) => {
    const info = byName.get(name);
    if (!info) return Promise.resolve();
    if (!loading.has(name))
      loading.set(
        name,
        (async () => {
          const t = Date.now();
          await verifySig(info, keys);
          const res = await fetch(info.url);
          if (!res.ok) throw new Error(`${info.url}: HTTP ${res.status}`);
          const nar = decompress(new Uint8Array(await res.arrayBuffer()));
          await verifyNar(info, nar);
          unpack(nar, mem, `/${name}`);
          onPath(info, Date.now() - t);
        })(),
      );
    return loading.get(name);
  };

  const ready = async (path) => {
    if (path !== "/") await load(top(path));
  };
  const enoent = () => Object.assign(new Error("ENOENT"), { code: "ENOENT" });

  return {
    load,
    async getattr(path) {
      if (path === "/") return { type: "dir", mode: 0o555 };
      if (!byName.has(top(path))) throw enoent();
      await ready(path);
      return mem.getattr(path);
    },
    async readdir(path) {
      // shortcut: unloaded entries report "dir"; getattr on lookup loads and answers the real type.
      if (path === "/") return [...byName.keys()].map((name) => ({ name, type: "dir" }));
      await ready(path);
      return mem.readdir(path);
    },
    async open(path, flags) {
      await ready(path);
      return mem.open(path, { ...flags, write: false });
    },
    async readlink(path) {
      await ready(path);
      return mem.readlink(path);
    },
  };
}
