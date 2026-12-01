# An office fleet: a WireGuard mesh, a shared build box, nightly backups, and metrics.
{
  yen,
  std,
  ...
}:
{
  imports = [
    std.modules.all
    std.kits.wireguard
    std.kits.remote-builders
    std.kits.borg
    std.kits.monitoring
  ];

  yen.host.gw = {
    addr = "203.0.113.1";
    system = yen.system.x86_64-linux;
  };
  yen.host.builder = {
    addr = "203.0.113.2";
    system = yen.system.x86_64-linux;
  };
  yen.mac.studio.addr = "203.0.113.3";

  # Each peer is named by ref. Only `gw` listens, so the others dial it (NAT-safe).
  yen.assemblies.office-vpn = yen.kits.wireguard {
    peer = {
      at = [
        yen.host.gw
        yen.host.builder
      ];
      settings = {
        openFirewall = true;
        peers = [
          {
            machine = yen.host.gw;
            tunnelIp = "10.40.0.1/32";
            publicKey = "gw-public-key";
            listenPort = 51820;
            privateKeyFile = "/run/keys/wg-gw";
          }
          {
            machine = yen.host.builder;
            tunnelIp = "10.40.0.2/32";
            publicKey = "builder-public-key";
            privateKeyFile = "/run/keys/wg-builder";
          }
        ];
      };
    };
  };

  # `builder` builds for the NixOS gateway and for the mac.
  yen.assemblies.builds = yen.kits.remote-builders {
    builder = {
      at = yen.host.builder;
      settings = {
        maxJobs = 16;
        supportedFeatures = [ "big-parallel" ];
        authorizedKeys = [ "ssh-ed25519 AAAAC3Nza-office-ci" ];
      };
    };
    client = {
      at = [
        yen.host.gw
        yen.mac.studio
      ];
      settings.sshKey = "/etc/nix/builder_ed25519";
    };
  };

  # `gw` keeps one repository per client host under its own directory.
  yen.assemblies.nightly = yen.kits.borg {
    server = {
      at = yen.host.gw;
      settings.baseDir = "/srv/backups";
    };
    client = {
      at = yen.host.builder;
      settings = {
        paths = [ "/var/lib/builds" ];
        startAt = "daily";
      };
    };
  };

  # `gw` scrapes node-exporter on every host of this assembly.
  yen.assemblies.metrics = yen.kits.monitoring {
    server.at = yen.host.gw;
    agent.at = [
      yen.host.gw
      yen.host.builder
    ];
  };
}
