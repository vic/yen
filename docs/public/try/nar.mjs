// NAR: verify (narHash + cache signature) and unpack into a MemoryFs.

const NIX32 = "0123456789abcdfghijklmnpqrsvwxyz";

/** Nix base32 of a byte string (nix's own bit order). */
export function nix32(bytes) {
  const len = Math.ceil((bytes.length * 8) / 5);
  let out = "";
  for (let n = len - 1; n >= 0; n--) {
    const b = n * 5;
    const i = b >> 3;
    const j = b & 7;
    const c = ((bytes[i] >> j) | (i + 1 < bytes.length ? bytes[i + 1] << (8 - j) : 0)) & 0x1f;
    out += NIX32[c];
  }
  return out;
}

const b64 = (s) => Uint8Array.from(atob(s), (c) => c.charCodeAt(0));

/** Public keys by name, e.g. { "cache.nixos.org-1": "6NCH..." }. */
export async function importKeys(keys) {
  const entries = await Promise.all(
    Object.entries(keys).map(async ([name, k]) => [name, await crypto.subtle.importKey("raw", b64(k), { name: "Ed25519" }, false, ["verify"])]),
  );
  return new Map(entries);
}

/** Reject a narinfo no trusted key signed. Fingerprint: 1;path;narHash;narSize;refs. */
export async function verifySig(info, keys) {
  const refs = info.references.map((r) => `/nix/store/${r}`).join(",");
  const fp = new TextEncoder().encode(`1;${info.storePath};${info.narHash};${info.narSize};${refs}`);
  for (const sig of info.sigs) {
    const at = sig.indexOf(":");
    const key = keys.get(sig.slice(0, at));
    if (key && (await crypto.subtle.verify({ name: "Ed25519" }, key, b64(sig.slice(at + 1)), fp))) return;
  }
  throw new Error(`no trusted signature: ${info.storePath}`);
}

/** Reject NAR bytes whose sha256 differs from the narinfo's NarHash. */
export async function verifyNar(info, nar) {
  const got = `sha256:${nix32(new Uint8Array(await crypto.subtle.digest("SHA-256", nar)))}`;
  if (got !== info.narHash) throw new Error(`narHash mismatch ${info.storePath}: ${got} != ${info.narHash}`);
}

/** Unpack NAR bytes at `root` in `fs` (a MemoryFs). */
export function unpack(nar, fs, root) {
  const view = new DataView(nar.buffer, nar.byteOffset, nar.byteLength);
  const dec = new TextDecoder();
  let at = 0;
  const bytes = () => {
    const n = Number(view.getBigUint64(at, true));
    const out = nar.subarray(at + 8, at + 8 + n);
    at += 8 + n + ((8 - (n % 8)) % 8);
    return out;
  };
  const str = () => dec.decode(bytes());
  const expect = (s) => {
    const got = str();
    if (got !== s) throw new Error(`bad NAR at ${at}: expected ${s}, got ${got}`);
  };
  const node = (path) => {
    expect("(");
    expect("type");
    const type = str();
    if (type === "regular") {
      let tag = str();
      const exec = tag === "executable";
      if (exec) str(), (tag = str());
      if (tag !== "contents") throw new Error(`bad NAR regular at ${at}: ${tag}`);
      fs.writeFile(path, bytes().slice(), { mode: exec ? 0o555 : 0o444 });
      expect(")");
    } else if (type === "symlink") {
      expect("target");
      fs.writeLink(path, str());
      expect(")");
    } else if (type === "directory") {
      fs.mkdirp(path, { mode: 0o555 });
      for (let tag = str(); tag !== ")"; tag = str()) {
        if (tag !== "entry") throw new Error(`bad NAR dir at ${at}: ${tag}`);
        expect("(");
        expect("name");
        const name = str();
        expect("node");
        node(`${path}/${name}`);
        expect(")");
      }
    } else throw new Error(`bad NAR type ${type}`);
  };
  expect("nix-archive-1");
  node(root);
  if (at !== nar.length) throw new Error(`NAR trailing bytes: ${nar.length - at}`);
}
