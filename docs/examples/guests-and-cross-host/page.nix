# Recipes: MicroVM guests embedded in parent hosts (`std.lib.microvmGuest`) and cycle-free cross-host peer meshes.
{
  yen,
  yenPkg,
  std,
  ...
}:
let
  d = yen.helpers.docs;
  res = yenPkg.eval {
    args = {
      inherit std;
    };
    modules = [
      ./_files
      d.stdOut
    ];
  };
in
{
  yen.page.guests-and-cross-host = {
    title = "MicroVMs, Containers & Peer Meshes";
    section = yen.section.recipes;
    target = "docs/guests-and-cross-host.md";
    order = 30;
    summary = "Embed MicroVM guests inside their parent host with `std.lib.microvmGuest` and generate full-mesh peer lists without NixOS infinite recursion.";
    checks = {
      eval-ok = res.ok;
      box1-embedded-both-microvms =
        res.out.nixos.box1.microvm.vms.api.config.services.nginx.enable
        && res.out.nixos.box1.microvm.vms.pg.config.services.postgresql.enable;
      mesh-peers-exclude-self =
        res.out.nixos.box1.networking.wireguard.interfaces.wg0.peers == [
          { endpoint = "198.51.100.20:51820"; }
        ]
        &&
          res.out.nixos.box2.networking.wireguard.interfaces.wg0.peers == [
            { endpoint = "198.51.100.10:51820"; }
          ];
    };
    body = ''
      Two classic multi-host NixOS problems cause endless headaches:
      1. **Guests inside hosts**: embedding MicroVMs or NixOS containers inside a parent host means passing config modules back and forth by hand.
      2. **Peer meshes**: reading another host's IP from `nixosConfigurations` triggers infinite recursion unless you maintain a separate hand-written peer table.

      In Yen, `std.modules.all` spawns every `guest` under its parent host (`on = yen.host.box1`), `std.lib.microvmGuest` forwards guest `nixos` modules straight into `microvm.vms.<guest>.config`, and `tree.select` reads every host's typed data without touching `nixosConfigurations`:

      ${d.file ./_files/fleet.nix "modules/fleet.nix"}

      ${d.file ./_files/mesh.nix "modules/mesh.nix"}

      Notice `box1` automatically embeds both MicroVMs AND pairs up with `box2` on WireGuard while excluding itself using `yen.lib.same`:

      ${d.output "nix eval .#nixos" res.out.nixos}

      Next, generate `flake.nix` inputs, GitHub Actions CI matrices, and fleet docs straight from your live fleet in [Self-Generating `flake.nix`, CI & Fleet Docs](/recipes/generated-files/).
    '';
  };
}
