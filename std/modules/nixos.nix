# Standard NixOS integration (`std.modules.nixos`):
# - Imports `machines` and `resources`
# - Bridges non-empty `firewall`, `persist`, `caches`, `unfree`, `insecure`, and `overlays` into `linux` `nixos`
# - Imports `home-manager.nixosModules.home-manager` once per host with embedded users when `home-manager != null`
# - Embeds `homeMode = embedded` user `hm` modules into `home-manager.users.<user>`
# - Emits `out.nixosConfigurations`, `out.homeConfigurations`, and `out.darwinConfigurations` using `channel` or top-level inputs
{
  yen,
  inputs ? { },
  nixpkgs ? inputs.nixpkgs or null,
  home-manager ? inputs.home-manager or null,
  nix-darwin ? inputs.nix-darwin or null,
  ...
}:
let
  b = builtins;

  pkgSrcFor =
    place:
    if (place.channel.nixpkgs or null) != null then
      place.channel.nixpkgs
    else if (place.on.channel.nixpkgs or null) != null then
      place.on.channel.nixpkgs
    else
      nixpkgs;

  pkgsForPlace =
    place:
    (
      fromHelper:
      if fromHelper != null then
        fromHelper
      else
        (pkgSrc: if pkgSrc != null then pkgSrc.legacyPackages.${place.system.name} or null else null) (
          pkgSrcFor place
        )
    )
      (yen.helpers.pkgsFor place);

  mkSystemArgs =
    place: modList: pkgSrc:
    {
      system = place.system.name;
      modules = modList;
    }
    // (
      if place.sharedPkgs && (pkgSrc.legacyPackages.${place.system.name} or null) != null then
        { pkgs = pkgSrc.legacyPackages.${place.system.name}; }
      else
        { }
    );
in
{
  imports = [
    ./machines.nix
    ./resources.nix
  ];

  yen.aspects.std-nixos-resources = {
    at = yen.kinds.linux;
    nixos =
      { sinks, ... }:
      (
        fwRules: persistEntries: cacheEntries: unfreeList: insecureList: overlayList:
        (
          trusted:
          yen.many (
            (
              if fwRules != [ ] then
                [
                  {
                    networking.firewall = {
                      allowedTCPPorts = b.concatMap (r: r.tcp or [ ]) fwRules;
                      allowedUDPPorts = b.concatMap (r: r.udp or [ ]) fwRules;
                    }
                    // (if trusted != [ ] then { trustedInterfaces = trusted; } else { });
                  }
                ]
              else
                [ ]
            )
            ++ (
              if persistEntries != [ ] then
                [
                  {
                    environment.persistence."/persist" = {
                      directories = b.concatMap (e: if b.isString e then [ e ] else e.directories or [ ]) persistEntries;
                      files = b.concatMap (e: if b.isString e then [ ] else e.files or [ ]) persistEntries;
                    };
                  }
                ]
              else
                [ ]
            )
            ++ (
              if cacheEntries != [ ] then
                [
                  {
                    nix.settings = {
                      extra-substituters = b.concatMap (e: if e ? url then [ e.url ] else [ ]) cacheEntries;
                      extra-trusted-public-keys = b.concatMap (
                        e: if e ? publicKey then [ e.publicKey ] else [ ]
                      ) cacheEntries;
                    };
                  }
                ]
              else
                [ ]
            )
            ++ (
              if unfreeList != [ ] || insecureList != [ ] || overlayList != [ ] then
                [
                  {
                    nixpkgs =
                      (if overlayList != [ ] then { overlays = overlayList; } else { })
                      // (
                        if unfreeList != [ ] || insecureList != [ ] then
                          {
                            config =
                              (
                                if unfreeList != [ ] then
                                  { allowUnfreePredicate = pkg: b.elem (pkg.pname or pkg.name or "") unfreeList; }
                                else
                                  { }
                              )
                              // (if insecureList != [ ] then { permittedInsecurePackages = insecureList; } else { });
                          }
                        else
                          { }
                      );
                  }
                ]
              else
                [ ]
            )
          )
        )
          (b.concatMap (r: r.trustedInterfaces or [ ]) fwRules)
      )
        sinks.firewall
        sinks.persist
        sinks.caches
        sinks.unfree
        sinks.insecure
        sinks.overlays;
  };

  yen.aspects.std-nixos-hm-base = {
    at = yen.kinds.linux.has (yen.kinds.user.where { homeMode = yen.homeMode.embedded; });
    nixos =
      if home-manager == null then
        null
      else
        { lib, ... }:
        {
          imports = [ home-manager.nixosModules.home-manager ];
          home-manager.useGlobalPkgs = lib.mkDefault true;
          home-manager.useUserPackages = lib.mkDefault true;
        };
  };

  yen.aspects.std-nixos-hm = {
    at = yen.at.all [
      (yen.at.parent yen.kinds.linux)
      (yen.kinds.user.where { homeMode = yen.homeMode.embedded; })
    ];
    nixos =
      { user, sinks, ... }:
      if sinks.hm == [ ] then null else { home-manager.users.${user.name}.imports = sinks.hm; };
  };

  yen.aspects.std-nixos-configurations = {
    at = yen.kinds.host;
    out =
      { host, sinks, ... }:
      (
        pkgSrc:
        if pkgSrc == null then
          { }
        else
          {
            nixosConfigurations.${host.name} = pkgSrc.lib.nixosSystem (mkSystemArgs host sinks.nixos pkgSrc);
          }
      )
        (pkgSrcFor host);
  };

  yen.aspects.std-home-configurations = {
    at = yen.kinds.home;
    out =
      { home, sinks, ... }:
      (
        hmSrc: pkgs:
        if hmSrc == null || pkgs == null then
          { }
        else
          {
            homeConfigurations.${home.name} = hmSrc.lib.homeManagerConfiguration {
              inherit pkgs;
              modules = sinks.hm;
            };
          }
      )
        (if (home.channel.homeManager or null) != null then home.channel.homeManager else home-manager)
        (pkgsForPlace home);
  };

  yen.aspects.std-darwin-configurations = {
    at = yen.kinds.mac;
    out =
      { mac, sinks, ... }:
      (
        darwinSrc: pkgSrc:
        if darwinSrc == null || pkgSrc == null then
          { }
        else
          {
            darwinConfigurations.${mac.name} = darwinSrc.lib.darwinSystem (
              mkSystemArgs mac sinks.darwin pkgSrc
            );
          }
      )
        (if (mac.channel.darwin or null) != null then mac.channel.darwin else nix-darwin)
        (pkgSrcFor mac);
  };
}
