# Model: Scopes, `spawns`, `pointing`, `matching`, `order`, and nested kinds.
{
  yen,
  yenPkg,
  ...
}:
let
  b = builtins;
  d = yen.helpers.docs;
  res = yenPkg.eval ./_files;
  scopeIds = map (s: s.id) res.scopes;
in
{
  yen.page.scopes-and-spawns = {
    title = "Scopes, Spawns & Nested Kinds";
    section = yen.section.model;
    target = "docs/scopes-and-spawns.md";
    order = 30;
    summary = "Build scope trees with `spawns`, `pointing`, `matching`, sibling `order`, and nested kinds.";
    checks = {
      eval-ok = res.ok;
      alice-only-on-prod =
        b.elem "host:web/user:alice" scopeIds && !(b.elem "host:lab/user:alice" scopeIds);
      nested-disk-routed = b.elem "nvme:500GB" res.out.notes.web;
    };
    body = ''
      Data instances live in a flat table until a kind's `spawns` brings them into the **scope tree**.
      One user instance can appear in multiple scopes (for example `host:web/user:alice` and `host:db/user:alice`).

      Yen gives you three clean ways to spawn child scopes:

      - **Direct function:** `spawns.host = _: yen.host;` spawns every host under `root`.
      - **`yen.lib.pointing fieldRef instances`:** spawns children whose reference field points at the parent.
      - **`yen.lib.matching fieldRef instances`:** spawns children whose selector field matches the parent.
      - **Nested kinds:** declaring `kinds.disk` inside `host` automatically spawns every `disk.<name>` attribute on each host, and you refer to it directly as `yen.kinds.host.disk`.

      ${d.file ./_files/fleet.nix "modules/fleet.nix"}

      ${d.file ./_files/data.nix "modules/data.nix"}

      Here are the resulting scope IDs and routed notes:

      ${d.value {
        scopes = scopeIds;
        inherit (res.out) notes;
      }}

      Use `order = -1;` on an instance when you want deterministic sibling ordering.
      Next, see why Yen queries declarations instead of merging them in [Data Is Queried, Not Merged](/model/queried-not-merged/).
    '';
  };
}
