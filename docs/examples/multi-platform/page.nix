# Guide: Multi-platform fleets (`std.modules.machines`: NixOS, nix-darwin, guests, walled homes).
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
      { yen, at, ... }:
      {
        yen.user.vic.email = "vic@example.org";
        yen.host.desktop = {
          system = yen.system.x86_64-linux;
          users = [ yen.user.vic ];
        };
        yen.mac.laptop = {
          system = yen.system.aarch64-darwin;
          users = [ yen.user.vic ];
        };
        yen.home."vic@desktop" = {
          user = yen.user.vic;
          on = yen.host.desktop;
          system = yen.system.x86_64-linux;
        };

        yen.aspects.all-os = {
          at = yen.kinds.machine;
          os = { machine, ... }: { host = machine.name; };
        };
        yen.aspects.linux-hm = {
          at = at.nearest yen.kinds.place (yen.kinds.place.where { system.linux = true; });
          hmLinux = {
            linux = true;
          };
        };
        yen.aspects.darwin-hm = {
          at = at.nearest yen.kinds.place (yen.kinds.place.where { system.darwin = true; });
          hmDarwin = {
            darwin = true;
          };
        };

        yen.kinds.host.sinks.nixos.into.out =
          { host, nixos, ... }:
          {
            nixosCount.${host.name} = b.length nixos;
          };
        yen.kinds.mac.sinks.darwin.into.out =
          { mac, darwin, ... }:
          {
            darwinCount.${mac.name} = b.length darwin;
          };
        yen.kinds.home.sinks.hm.into.out =
          { home, hm, ... }:
          {
            homeCount.${home.name} = b.length hm;
          };
      }
    )
  ];
in
{
  yen.page.multi-platform = {
    title = "Multi-Platform Fleets (`std`)";
    section = yen.section.guide;
    target = "docs/multi-platform.md";
    order = 100;
    summary = "Target NixOS, nix-darwin, microVMs, and standalone walled Home Manager from one typed topology.";
    checks = {
      eval-ok = res.ok;
      desktop-got-nixos = res.out.nixosCount.desktop == 1;
      laptop-got-darwin = res.out.darwinCount.laptop == 1;
      standalone-home-got-linux-hm = res.out.homeCount."vic@desktop" == 1;
    };
    body = ''
      `std.modules.machines` defines a clean inheritance hierarchy:

      - `yen.kinds.place` (shared `system` ref, `hm`, `hmLinux`, `hmDarwin`, `osConfig`)
      - `yen.kinds.machine` (`extends = yen.kinds.place`; `os` forwards into `nixos`/`darwin`)
      - `yen.kinds.host`, `yen.kinds.mac`, `yen.kinds.guest` (`extends = yen.kinds.machine`)
      - `yen.kinds.home` (`extends = yen.kinds.place`, `wall = true`, `passUp = [ yen.kinds.root.sinks.out ]`)

      Write cross-platform rules once against `yen.kinds.machine` or `at.nearest yen.kinds.place (yen.kinds.place.where { system.darwin = true; })`.
    '';
  };
}
