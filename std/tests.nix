# Fast pure-Nix verification suite for `yen/std` (`machines`, `resources`, `targets`, and all 9 kits).
{
  yen,
  std,
}:
let
  b = builtins;
  t = std.modules.targets;

  homelabFleet = yen.eval (
    { yen, ... }:
    {
      imports = [
        std.modules.all
        std.kits.homelab
        std.kits.postgres
        std.kits.remote-builders
        std.kits.disko
      ];

      yen.user.vic = {
        email = "vic@example.com";
        groups = [ "wheel" ];
      };

      yen.host.nas = {
        addr = "10.0.0.10";
        system = yen.system.x86_64-linux;
        users = [ yen.user.vic ];
      };
      yen.host.web = {
        addr = "10.0.0.20";
        system = yen.system.x86_64-linux;
        users = [ yen.user.vic ];
      };
      yen.mac.book = {
        addr = "10.0.0.30";
        users = [ yen.user.vic ];
      };
      # Standalone home hosted under `nas` with wall isolating host sinks!
      yen.home."vic@nas" = {
        user = yen.user.vic;
        on = yen.host.nas;
      };

      yen.assemblies.lab = yen.kits.homelab {
        hub.at = yen.host.nas;
        node.at = yen.host.web;
      };
      yen.assemblies.db = yen.kits.postgres {
        server.at = yen.host.nas;
        client.at = yen.host.web;
      };
      yen.assemblies.buildfarm = yen.kits.remote-builders {
        builder.at = yen.host.nas;
        client.at = yen.host.web;
      };
      yen.assemblies.disks = yen.kits.disko {
        machine.at = yen.host.nas;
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
        nixos = t.firewallModule { from = yen.kinds.machine.sinks.firewall; };
        out = { scope, sinks, ... }: {
          fwPorts.${scope.name} =
            (t.firewallModule { from = yen.kinds.machine.sinks.firewall; } { inherit sinks; })
            .networking.firewall;
          persistDirs.${scope.name} =
            (t.persistModule { from = yen.kinds.machine.sinks.persist; } { inherit sinks; })
            .environment.persistence."/persist".directories;
          overlayCount.${scope.name} = b.length sinks.overlays;
        };
      };

      yen.aspects.darwin-probe = {
        at = yen.kinds.mac;
        darwin.system.defaults.dock.autohide = true;
        out = { mac, sinks, ... }: {
          darwinCount.${mac.name} = b.length sinks.darwin;
        };
      };
    }
  );

  nasMods = map (m: b.head m.imports) (homelabFleet.reduced.nixos."host:nas" or [ ]);
  webMods = map (m: b.head m.imports) (homelabFleet.reduced.nixos."host:web" or [ ]);

  assertions = {
    fleetOk = homelabFleet.ok;
    nasHasSshdAndBorgAndPrometheusAndPostgres =
      b.any (m: m ? services && m.services ? openssh) nasMods
      && b.any (m: m ? services && m.services ? borgbackup) nasMods
      && b.any (m: m ? services && m.services ? prometheus) nasMods
      && b.any (m: m ? services && m.services ? postgresql) nasMods
      && b.any (m: m ? disko) nasMods;
    webHasBorgJobAndWgAndDbUrlAndBuildMachines =
      b.any (m: m ? services && m.services ? borgbackup && m.services.borgbackup ? jobs) webMods
      && b.any (m: m ? networking && m.networking ? wireguard) webMods
      && b.any (
        m: m ? environment && m.environment ? variables && m.environment.variables ? DATABASE_URL
      ) webMods
      && b.any (m: m ? nix && m.nix ? buildMachines) webMods;
    homeWallBlocksNixosLeak = !(b.any (m: m ? services && m.services ? evilLeak) nasMods);
    firewallCollectedTcpAndUdp =
      b.elem 22 homelabFleet.out.fwPorts.nas.allowedTCPPorts
      && b.elem 5432 homelabFleet.out.fwPorts.nas.allowedTCPPorts
      && b.elem 51820 homelabFleet.out.fwPorts.nas.allowedUDPPorts;
    persistCollectedBorgPostgresProm =
      b.elem "/srv/borg" homelabFleet.out.persistDirs.nas
      && b.elem "/var/lib/postgresql" homelabFleet.out.persistDirs.nas
      && b.elem "/var/lib/prometheus2" homelabFleet.out.persistDirs.nas;
    rawOverlayPreserved = homelabFleet.out.overlayCount.nas == 1;
    darwinRoutedCleanly = homelabFleet.out.darwinCount.book == 1;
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
