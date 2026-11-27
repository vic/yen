# Guide: First-class `yen.kits`, `parts` composition, `yen.assemblies`, and `peers` isolation.
{
  yen,
  yenPkg,
  std,
  ...
}:
let
  b = builtins;
  res = yenPkg.eval [
    std.modules.all
    std.kits.sshd
    std.kits.borg
    std.kits.wireguard
    std.kits.monitoring
    std.kits.homelab
    (
      { yen, ... }:
      {
        yen.host.nas.addr = "10.0.0.10";
        yen.host.box.addr = "10.0.0.11";

        yen.assemblies.home = yen.kits.homelab {
          hub.at = yen.host.nas;
          node.at = yen.host.box;
        };

        yen.kinds.host.sinks.firewall.into.out =
          { host, firewall, ... }:
          {
            ports.${host.name} = b.concatMap (r: (r.tcp or [ ]) ++ (r.udp or [ ])) firewall;
          };
      }
    )
  ];
in
{
  yen.page.kits-and-assemblies = {
    title = "Kits & Assemblies";
    section = yen.section.guide;
    target = "docs/kits-and-assemblies.md";
    order = 90;
    summary = "Declare reusable multi-host protocols with `yen.kits`, compose kits via `parts`, and wire fleets via `yen.assemblies`.";
    checks = {
      eval-ok = res.ok;
      nas-got-ssh-and-wg = b.elem 22 res.out.ports.nas && b.elem 51820 res.out.ports.nas;
      box-got-ssh-and-wg = b.elem 22 res.out.ports.box && b.elem 51820 res.out.ports.box;
    };
    body = ''
      A **kit** (`yen.kits.<name>`) packages a reusable multi-role protocol:

      - Typed `settings` schema
      - Typed `roles` (each with `min`/`max` cardinality and per-role sink emissions)
      - Optional `exports` computed from settings and role bindings
      - Optional `parts` that instantiate sub-kits cleanly (`homelab` composes `sshd`, `borg`, `wireguard`, and `monitoring` in one declaration)

      An **assembly** (`yen.assemblies.<name> = yen.kits.homelab { ... };`) instantiates a kit with concrete ref bindings. Separate assemblies of the same kit are strictly isolated via `peers.<role>.{all,one,maybe}`.
    '';
  };
}
