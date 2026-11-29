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
    };
    body = ''
      Every NixOS user knows this friction:
      - You enable VS Code in Home Manager, run `nixos-rebuild`, and hit an unfree package error until you ALSO whitelist `"vscode"` in your host's `nixpkgs.config.allowUnfreePredicate`.
      - You add a service, then remember to edit three other files for `networking.firewall`, `environment.persistence`, and secrets.

      `std.modules.resources` (included in `std.modules.all`) fixes this by putting shared resource sinks directly onto every machine and place.
      Any feature — even a user-level Home Manager aspect — emits what it needs right where it lives, and Yen bubbles it up and checks for name clashes.

      ${d.file ./_files/fleet.nix "modules/fleet.nix"}

      Notice `code-editor` runs on `yen.user.dev`, yet `"vscode"` lands in `box`'s `unfree` list automatically:

      ${d.output "nix eval .#unfree + .#firewall + .#persist + .#services + .#secrets" res.out}

      ## Wiring resources straight into NixOS

      Three one-line helpers in `std.lib` convert those sinks into real NixOS modules (zero boilerplate per host):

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

      ## Resource sinks included in `std.modules.all`

      ${d.table
        [ "Sink" "Combine rule" "What it collects" ]
        [
          [
            "`unfree`, `insecure`"
            "`reduce.flat`"
            "Package names whitelisted via `std.lib.nixpkgsModule`"
          ]
          [
            "`overlays`"
            "`reduce.list` (`raw = true`)"
            "Nixpkgs overlays attached by any host or user feature"
          ]
          [
            "`firewall`"
            "`reduce.list`"
            "`{ tcp = [...]; udp = [...]; }` rules fed to `std.lib.firewallModule`"
          ]
          [
            "`persist`, `cache`"
            "`reduce.list`"
            "Impermanence directories and files fed to `std.lib.persistModule`"
          ]
          [
            "`services`, `secrets`"
            "`reduce.keyed (x: x.name)`"
            "Unique per-host registries — duplicate names fail closed (`key-conflict`)"
          ]
          [
            "`persistHome`, `cacheHome`, `liveLinks`"
            "User-level lists / merge"
            "Home persistence and live dotfile symlinks"
          ]
          [
            "`homebrew`"
            "`reduce.merge`"
            "macOS Homebrew brews and casks"
          ]
          [
            "`fleetServices`"
            "`reduce.keyed`"
            "Whole-fleet service directory keyed by `host:name`"
          ]
        ]
      }

      Next, package multi-host services into reusable blueprints in [Building Composable Kits & Assemblies](/std/kits-and-assemblies/).
    '';
  };
}
