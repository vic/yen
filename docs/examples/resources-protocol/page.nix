# Guide: Standard Resource Protocol (`std.modules.resources`: firewall, persist, unfree, raw overlays).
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
    (
      { yen, ... }:
      {
        yen.host.edge = { };

        yen.aspects.web = {
          at = yen.host.edge;
          firewall.tcp = [
            80
            443
          ];
          persist.directories = [ "/var/lib/caddy" ];
          unfree = [ "1password-cli" ];
          overlays = final: prev: { };
        };

        yen.kinds.host.sinks.firewall.into.out =
          { host, sinks, ... }:
          {
            fw.${host.name} = std.lib.firewallModule { from = yen.kinds.host.sinks.firewall; } {
              inherit sinks;
            };
          };
        yen.kinds.host.sinks.persist.into.out =
          { host, sinks, ... }:
          {
            persist.${host.name} = std.lib.persistModule { from = yen.kinds.host.sinks.persist; } {
              inherit sinks;
            };
          };
        yen.kinds.host.sinks.overlays.into.out =
          { host, overlays, ... }:
          {
            overlayCount.${host.name} = b.length overlays;
          };
      }
    )
  ];
in
{
  yen.page.resources-protocol = {
    title = "Standard Resource Protocol";
    section = yen.section.guide;
    target = "docs/resources-protocol.md";
    order = 110;
    summary = "Decouple kits from OS specifics using typed `firewall`, `persist`, `secrets`, `unfree`, and `overlays` sinks.";
    checks = {
      eval-ok = res.ok;
      fw-ports-merged =
        res.out.fw.edge.networking.firewall.allowedTCPPorts == [
          80
          443
        ];
      persist-dir-merged =
        res.out.persist.edge.environment.persistence."/persist".directories == [
          "/var/lib/caddy"
        ];
      raw-overlay-kept = res.out.overlayCount.edge == 1;
    };
    body = ''
      `std.modules.resources` provides standard sinks so kits and aspects declare **what** they need (`firewall`, `persist`, `cache`, `secrets`, `services`, `unfree`, `overlays`, `liveLinks`, `homebrew`), while fleet adapters (`std.lib.firewallModule`, `std.lib.persistModule`, `std.lib.nixpkgsModule`) decide **how** to render them for each platform.
    '';
  };
}
