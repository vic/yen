# Std: Shared cross-platform resource sinks (`unfree`, `firewall`, `persist`, `secrets`, `services`, `overlays`).
{
  yen,
  yenPkg,
  std,
  ...
}:
let
  b = builtins;
  d = yen.helpers.docs;
  res = yenPkg.eval [
    std.modules.all
    ./_files/fleet.nix
    (
      { yen, ... }:
      {
        yen.kinds.host.sinks = {
          unfree.into.out = { host, unfree, ... }: { unfree.${host.name} = unfree; };
          firewall.into.out =
            { host, firewall, ... }:
            {
              firewall.${host.name} = b.concatMap (r: r.tcp or [ ]) firewall;
            };
          persist.into.out =
            { host, persist, ... }:
            {
              persist.${host.name} = b.concatMap (p: p.directories or [ ]) persist;
            };
          services.into.out = { host, services, ... }: { services.${host.name} = services; };
          secrets.into.out = { host, secrets, ... }: { secrets.${host.name} = secrets; };
        };
      }
    )
  ];
  clash = yenPkg.eval [
    std.modules.all
    ./_files/fleet.nix
    (
      { yen, ... }:
      {
        yen.aspects.claim-a = {
          at = yen.host.box;
          ports = {
            port = 8080;
            owner = "api";
          };
        };
        yen.aspects.claim-b = {
          at = yen.host.box;
          ports = {
            port = 8080;
            owner = "web";
          };
        };
      }
    )
  ];
in
{
  yen.page.resources-protocol = {
    title = "Bubbling `unfree`, Firewall, Secrets & Persist";
    section = yen.section.std;
    target = "docs/resources-protocol.md";
    order = 30;
    summary = "Declare unfree packages, firewall ports, impermanence paths, and secrets right inside the feature that needs them — with automatic bubbling and clash checks.";
    checks = {
      eval-ok = res.ok;
      user-unfree-bubbled-to-host = res.out.unfree.box == [ "vscode" ];
      firewall-and-persist-collected =
        res.out.firewall.box == [ 8080 ] && res.out.persist.box == [ "/var/lib/app" ];
      service-and-secret-registered =
        res.out.services.box.app.port == 8080
        && res.out.secrets.box."app-key".path == "/run/secrets/app-key";
      port-conflict-detected = !clash.ok && b.any (e: (e.code or "") == "port-conflict") clash.errors;
    };
    body = ''
      ${d.std.modules.resources} (included in ${d.std.modules.all}) puts shared resource sinks directly onto every machine, user, and place.
      A Home Manager aspect can declare `"vscode"` in `unfree` right beside installing it, and a service aspect can declare its firewall port, `/persist` directory, and secret in the same file — Yen bubbles user needs upward and checks for duplicate names automatically.

      ${d.file ./_files/fleet.nix "modules/fleet.nix"}

      Notice `code-editor` runs on `yen.user.dev`, yet `"vscode"` lands in `box`'s `unfree` list automatically:

      ${d.output "nix eval .#unfree + .#firewall + .#persist + .#services + .#secrets" res.out}

      ## Wiring resources straight into NixOS

      Importing ${d.std.modules.nixos} bridges `firewall`, `persist`, `caches`, `unfree`, `insecure`, and `overlays` into NixOS automatically.
      Or use three one-line helpers in `std.lib` to convert those sinks explicitly:

      ${d.nix ''
        yen.kinds.host.sinks = {
          firewall.into.nixos = std.lib.firewallModule { from = yen.kinds.machine.sinks.firewall; };
          persist.into.nixos = std.lib.persistModule { from = yen.kinds.machine.sinks.persist; };
          unfree.into.nixos = std.lib.nixpkgsModule {
            unfreeFrom = yen.kinds.place.sinks.unfree;
            overlaysFrom = yen.kinds.place.sinks.overlays;
          };
        };
      ''}

      ## Resource sinks included in ${d.std.modules.all}

      ${d.table
        [ "Sink" "Combine rule" "What it collects" ]
        [
          [
            "`unfree`, `insecure`"
            "`yen.reduce.flat`"
            "Package names whitelisted via ${d.std.lib.nixpkgsModule}"
          ]
          [
            "`overlays`"
            "`yen.reduce.list` (`raw = true`)"
            "Nixpkgs overlays attached by any host or user feature"
          ]
          [
            "`firewall`"
            "`yen.reduce.list`"
            "`{ tcp = [...]; udp = [...]; trustedInterfaces = [...]; }` rules fed to ${d.std.lib.firewallModule}"
          ]
          [
            "`ports`"
            "Pairwise bind/proto/port checker"
            "Host port claims (`{ port; proto?; bind?; owner?; }`) rejecting overlaps with `port-conflict`"
          ]
          [
            "`persist`, `cache`"
            "`yen.reduce.list`"
            "Impermanence directories and files fed to ${d.std.lib.persistModule}"
          ]
          [
            "`services`, `secrets`"
            "`yen.reduce.keyed (x: x.name)`"
            "Unique per-host registries — duplicate names fail closed (`key-conflict`)"
          ]
          [
            "`persistHome`, `cacheHome`, `liveLinks`"
            "User-level lists / merge"
            "Home persistence and live dotfile symlinks"
          ]
          [
            "`homebrew`"
            "`yen.reduce.merge`"
            "macOS Homebrew brews and casks"
          ]
          [
            "`fleetServices`"
            "`yen.reduce.keyed`"
            "Whole-fleet service directory keyed by `host:name`"
          ]
        ]
      }

      Every std kind and sink is listed in [Std Kinds & Sinks Reference](/reference/std-kinds-reference/).

      Next, package multi-host services into reusable blueprints in [Building Composable Kits & Assemblies](/std/kits-and-assemblies/).
    '';
  };
}
