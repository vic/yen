# Model: Scopes, `spawns`, `pointing`, `matching`, `order`, and nested kinds generating NixOS mounts and accounts.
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
    summary = "Mount nested host disks and provision users across matching hosts with `spawns`, `pointing`, and `matching`.";
    checks = {
      eval-ok = res.ok;
      alice-only-on-prod =
        b.elem "host:web/user:alice" scopeIds && !(b.elem "host:lab/user:alice" scopeIds);
      web-mounted-disk-and-user =
        res.out.nixos.web.fileSystems."/mnt/data".fsType == "xfs"
        && res.out.nixos.web.users.users.alice.isNormalUser;
      lab-has-no-alice = !(res.out.nixos ? lab);
    };
    body = ''
      Often a user belongs on every production host, or a host declares several disks.
      You want those children to appear inside the right host automatically.
      `spawns` builds that tree:

      - **`yen.lib.matching fieldRef instances`** spawns users onto every host matching their selector (no copying user lists into every host file).
      - **`yen.lib.pointing fieldRef instances`** spawns guests or homes under the host their `on` field points at.
      - **Nested kinds (`kinds.disk` inside `host`)** turn `yen.host.web.disk.data` into child scopes referenced as `yen.kinds.host.disk`, emitting straight into the parent host's `nixos` sink.

      ${d.file ./_files/fleet.nix "modules/fleet.nix"}

      ${d.file ./_files/data.nix "modules/data.nix"}

      Inspect the spawned scope tree and the resulting NixOS config from your shell:

      ${d.sh ''
        nix eval --json .#yen.scopes --apply 'map (s: s.id)'
        nix eval .#nixos
      ''}

      ${d.output "nix eval .#nixos" res.out.nixos}

      Use `order = -1;` on any instance when sibling evaluation order matters.
      Next, see why Yen prevents silent overwrites across files in [Data Is Queried, Not Merged](/model/queried-not-merged/).
    '';
  };
}
