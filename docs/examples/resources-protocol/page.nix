# Std: Shared cross-platform resource sinks (`std.modules.resources`).
{
  yen,
  yenPkg,
  std,
  ...
}:
let
  d = yen.helpers.docs;
  res = yenPkg.eval [
    std.modules.machines
    std.modules.resources
    ./_files/fleet.nix
  ];
in
{
  yen.page.resources-protocol = {
    title = "Shared Resources Protocol";
    section = yen.section.std;
    target = "docs/resources-protocol.md";
    order = 30;
    summary = "Collect `unfree`, `insecure`, `overlays`, `services`, `firewall`, `secrets`, and `persist` from any aspect or user.";
    checks = {
      eval-ok = res.ok;
      user-unfree-bubbled-to-host = res.out.unfree.box == [ "vscode" ];
      service-registered = res.out.services.box.app.port == 8080;
      secret-registered = res.out.secrets.box."app-key".path == "/run/secrets/app-key";
    };
    body = ''
      Instead of scattering `allowUnfreePredicate`, firewall rules, and secret paths across disconnected files, `std.modules.resources` attaches typed resource sinks directly onto `place` and `machine`.
      Any aspect on a host, guest, or user can emit into them, and Yen bubbles and checks them cleanly.

      ${d.file ./_files/fleet.nix "modules/fleet.nix"}

      Notice `code-editor` runs on `yen.user.dev`, yet `"vscode"` automatically lands in `box`'s `unfree` sink.
      Inspect the collected resources with `nix eval`:

      ${d.sh ''
        nix eval .#unfree
        nix eval .#services
        nix eval .#secrets
      ''}

      ${d.output "nix eval .#unfree + .#services + .#secrets" res.out}

      ## Sinks provided by `std.modules.resources`

      ${d.table
        [ "Sink" "On kind" "Reducer & purpose" ]
        [
          [
            "`unfree`, `insecure`"
            "`place`"
            "`reduce.flat` — package names passed into `std.lib.nixpkgsModule`"
          ]
          [
            "`overlays`"
            "`place`"
            "`reduce.list` (`raw = true`) — raw Nixpkgs overlays"
          ]
          [
            "`persistHome`, `cacheHome`, `liveLinks`, `agentExtensions`"
            "`place`"
            "User-level persistence, live dotfile links, and agent extensions"
          ]
          [
            "`services`, `secrets`"
            "`machine`"
            "`reduce.keyed (x: x.name)` — catches duplicate service or secret names (`key-conflict`)"
          ]
          [
            "`firewall`"
            "`machine`"
            "`reduce.list` — TCP/UDP rules fed into `std.lib.firewallModule`"
          ]
          [
            "`persist`, `cache`, `homebrew`"
            "`machine`"
            "Impermanence paths, cache directories, and Darwin Homebrew entries"
          ]
          [
            "`fleetServices`"
            "`root`"
            "`reduce.keyed` — fleet-wide service registry keyed by `host:name`"
          ]
        ]
      }

      Next, explore all 9 built-in kits in [Built-In Kits Catalog](/std/standard-kits/).
    '';
  };
}
