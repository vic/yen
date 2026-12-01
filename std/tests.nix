# Fast pure-Nix verification suite for `yen/std` (`machines`, `resources`, `targets`, and all 11 generic kits).
{
  yen,
  std,
}:
let
  b = builtins;
  t = std.modules.targets;

  stubLib = {
    mkDefault = x: x;
  };

  evalMod = m: if b.isFunction m || (b.isAttrs m && m ? __functor) then m { lib = stubLib; } else m;

  homelabFleet = yen.eval (
    { yen, ... }:
    {
      imports = [
        std.modules.all
        std.kits.homelab
        std.kits.postgres
        std.kits.wireguard
        std.kits.remote-builders
        std.kits.disko
        std.kits.host-files
      ];

      yen.user.vic = {
        email = "vic@example.com";
        groups = [ "wheel" ];
      };

      yen.host.nas = {
        addr = "198.51.100.10";
        system = yen.system.x86_64-linux;
        users = [ yen.user.vic ];
      };
      yen.host.web = {
        addr = "198.51.100.20";
        system = yen.system.x86_64-linux;
        users = [ yen.user.vic ];
      };
      yen.mac.book = {
        addr = "198.51.100.30";
        users = [ yen.user.vic ];
      };
      # Standalone home hosted under `nas` with wall isolating host sinks!
      yen.home."vic@nas" = {
        user = yen.user.vic;
        on = yen.host.nas;
      };
      # Standalone home hosted under `book` (`home.fields.on` accepts `machine`!)
      yen.home."vic@book" = {
        user = yen.user.vic;
        on = yen.mac.book;
      };

      yen.assemblies.lab = yen.kits.homelab {
        hub.at = yen.host.nas;
        node.at = yen.host.web;
      };
      yen.assemblies.mesh = yen.kits.wireguard {
        peer = {
          at = [
            yen.host.nas
            yen.host.web
          ];
          settings = {
            openFirewall = true;
            peers = [
              {
                machine = yen.host.nas;
                tunnelIp = "10.99.0.1/32";
                publicKey = "nas-pub-key";
                listenPort = 51820;
              }
              {
                machine = yen.host.web;
                tunnelIp = "10.99.0.2/32";
                publicKey = "web-pub-key";
              }
            ];
          };
        };
      };
      yen.assemblies.db = yen.kits.postgres {
        server = {
          at = yen.host.nas;
          settings = {
            databases = [ "app" ];
            openFirewall = true;
          };
        };
        client = {
          at = yen.host.web;
          settings.envVar = "APP_DB_URL";
        };
      };
      yen.assemblies.buildfarm = yen.kits.remote-builders {
        builder.at = yen.host.nas;
        client.at = [
          yen.host.web
          yen.mac.book
        ];
      };
      yen.assemblies.disks = yen.kits.disko {
        machine = {
          at = yen.host.nas;
          settings.file = ./default.nix;
        };
      };

      # Verify `hmLinux` on `user` does NOT leak onto macOS (`book`)!
      yen.aspects.linux-only-hm = {
        at = yen.kinds.user;
        hmLinux.programs.foot.enable = true;
      };

      # Verify user-level `unfree` bubbles up to `host`!
      yen.aspects.user-unfree = {
        at = yen.user.vic;
        unfree = [ "vscode" ];
      };

      yen.aspects.home-wall-probe = {
        at = yen.kinds.home;
        hm.programs.git.enable = true;
        # This OS emission from inside a standalone home MUST be stopped by `home.wall`!
        nixos.services.evilLeak = true;
      };

      yen.aspects.overlays-and-fw = {
        at = yen.kinds.host;
        overlays = final: prev: { custom = prev; };
        unfree = [ "nvidia-x11" ];
        caches = {
          url = "https://cache.example.org";
          publicKey = "cache.example.org-1:AAAA";
        };
        out =
          { scope, sinks, ... }:
          {
            fwPorts.${scope.name} =
              (t.firewallModule { from = yen.kinds.machine.sinks.firewall; } { inherit sinks; })
              .networking.firewall;
            persistDirs.${scope.name} =
              (t.persistModule { from = yen.kinds.machine.sinks.persist; } { inherit sinks; })
              .environment.persistence."/persist".directories;
            caches.${scope.name} =
              (t.cachesModule { from = yen.kinds.machine.sinks.caches; } { inherit sinks; }).nix.settings;
            unfree.${scope.name} = sinks.unfree;
            overlayCount.${scope.name} = b.length sinks.overlays;
          };
      };

      yen.aspects.darwin-probe = {
        at = yen.kinds.mac;
        darwin.system.defaults.dock.autohide = true;
        out =
          { mac, sinks, ... }:
          {
            darwinMods.${mac.name} = map (m: evalMod (b.head m.imports)) sinks.darwin;
          };
      };
    }
  );

  # `colmena` writes one node per host; the hive's `meta` is set once, by the fleet.
  colmenaFleet = yen.eval (
    { yen, ... }:
    {
      imports = [ std.modules.all ];
      yen.host.a = { };
      yen.host.b = { };
      yen.aspects.sshd = {
        at = yen.kinds.host;
        nixos.services.openssh.enable = true;
      };
      yen.kinds.host.sinks.nixos.into.out = t.colmena { from = yen.kinds.host.sinks.nixos; };
      yen.aspects.hive-meta = {
        at = yen.root;
        out.colmena.meta.nixpkgs = {
          lib.nixosSystem = args: args;
        };
      };
    }
  );

  nasMods = map (m: evalMod (b.head m.imports)) (homelabFleet.reduced.nixos."host:nas" or [ ]);
  webMods = map (m: evalMod (b.head m.imports)) (homelabFleet.reduced.nixos."host:web" or [ ]);
  bookUserHm = homelabFleet.reduced.hm."mac:book/user:vic" or [ ];
  nasUserHm = homelabFleet.reduced.hm."host:nas/user:vic" or [ ];

  # Verify `useGlobalPkgs` gate on `targets.nixpkgsModule` (Den #803 parity!)
  hmNixpkgsMod =
    t.nixpkgsModule
      {
        unfreeFrom = {
          __sink.name = "unfree";
        };
        insecureFrom = {
          __sink.name = "insecure";
        };
        respectGlobalPkgs = true;
      }
      {
        sinks = {
          unfree = [ "vscode" ];
          insecure = [ "openssl-1.1" ];
        };
      };

  embeddedGlobal = hmNixpkgsMod {
    config.submoduleSupport.enable = true;
    osConfig.home-manager.useGlobalPkgs = true;
  };
  standaloneOnGlobalHost = hmNixpkgsMod {
    config.submoduleSupport.enable = false;
    osConfig.home-manager.useGlobalPkgs = true;
  };

  wgPeersOnWeb =
    (b.head (b.filter (m: m ? networking && m.networking ? wireguard) webMods))
    .networking.wireguard.interfaces.wg0.peers;
  builderUserOnNas = (b.head (b.filter (m: m ? users && m.users ? groups) nasMods)).users;

  assertions = {
    fleetOk = homelabFleet.ok;
    nasHasSshdAndBorgAndPrometheusAndPostgresAndDisko =
      b.any (m: m ? services && m.services ? openssh) nasMods
      && b.any (m: m ? services && m.services ? borgbackup) nasMods
      && b.any (m: m ? services && m.services ? prometheus) nasMods
      && b.any (m: m ? services && m.services ? postgresql) nasMods
      && b.any (m: m ? imports && b.elem ./default.nix m.imports) nasMods;
    webHasBorgWgDbUrlAndBuildMachines =
      b.any (m: m ? services && m.services ? borgbackup && m.services.borgbackup ? jobs) webMods
      && b.any (m: m ? networking && m.networking ? wireguard) webMods
      && b.any (
        m: m ? environment && m.environment ? variables && m.environment.variables ? APP_DB_URL
      ) webMods
      && b.any (m: m ? nix && m.nix ? buildMachines) webMods;
    wireguardNonOverlappingPerPeerAllowedIps =
      b.length wgPeersOnWeb == 1
      && (b.head wgPeersOnWeb).allowedIPs == [ "10.99.0.1/32" ]
      && (b.head wgPeersOnWeb).endpoint == "198.51.100.10:51820";
    remoteBuilderHasValidSystemUserGroupAndReachesDarwin =
      builderUserOnNas.users.nixbuild.group == "nixbuild"
      && builderUserOnNas.groups ? nixbuild
      && b.any (m: m ? nix && m.nix ? buildMachines) homelabFleet.out.darwinMods.book;
    remoteBuilderLeavesProtocolToNixos = b.all (
      m: !(m ? nix && m.nix ? buildMachines) || b.all (bm: !(bm ? protocol)) m.nix.buildMachines
    ) webMods;
    hmLinuxGuardedAgainstMac = b.length nasUserHm == 1 && bookUserHm == [ ];
    userUnfreeBubbledToHost =
      b.elem "vscode" homelabFleet.out.unfree.nas && b.elem "nvidia-x11" homelabFleet.out.unfree.nas;
    cachesModuleCollected =
      homelabFleet.out.caches.nas.extra-substituters == [ "https://cache.example.org" ];
    homeWallBlocksNixosLeak = !(b.any (m: m ? services && m.services ? evilLeak) nasMods);
    firewallOptInCollectedOnlyRequestedPorts =
      b.elem 5432 homelabFleet.out.fwPorts.nas.allowedTCPPorts
      && !(b.elem 9090 homelabFleet.out.fwPorts.nas.allowedTCPPorts)
      && b.elem 51820 homelabFleet.out.fwPorts.nas.allowedUDPPorts;
    persistCollectedBorgPostgresProm =
      b.elem "/srv/borg" homelabFleet.out.persistDirs.nas
      && b.elem "/var/lib/postgresql" homelabFleet.out.persistDirs.nas
      && b.elem "/var/lib/prometheus2" homelabFleet.out.persistDirs.nas;
    nixpkgsModuleRespectsGlobalPkgsOnEmbeddedAndKeepsStandalone =
      embeddedGlobal == { }
      && standaloneOnGlobalHost.nixpkgs.config.permittedInsecurePackages == [ "openssl-1.1" ]
      && standaloneOnGlobalHost.nixpkgs.config.allowUnfreePredicate { pname = "vscode"; };
    rawOverlayPreserved = homelabFleet.out.overlayCount.nas == 1;
    colmenaNodesWithOneMeta =
      colmenaFleet.ok
      &&
        b.attrNames colmenaFleet.out.colmena == [
          "a"
          "b"
          "meta"
        ];
    targetsBuilderUniform =
      (t.nixos
        {
          from = {
            __sink.name = "nixos";
          };
          builder = args: args;
        }
        {
          scope = {
            name = "nas";
            system.name = "x86_64-linux";
          };
          sinks.nixos = [ { a = 1; } ];
        }
      ).nixosConfigurations.nas.system == "x86_64-linux";
  };

  failed = b.filter (k: !assertions.${k}) (b.attrNames assertions);
in
{
  inherit assertions failed;
  summary = {
    ok = failed == [ ];
    total = b.length (b.attrNames assertions);
    passed = b.length (b.attrNames assertions) - b.length failed;
    inherit failed;
  };
}
