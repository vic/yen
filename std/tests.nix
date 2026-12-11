# Fast pure-Nix verification suite for `yen/std` (`machines`, `resources`, `targets`, and all 17 generic kits).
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
      # Hostless standalone home spawned under `root` (`on = null`)
      yen.home."vic@cloud".user = yen.user.vic;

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
        # This OS emission from inside a standalone home MUST be stopped by `home.intercept` (`block`)!
        nixos.services.evilLeak = true;
        out = { home, ... }: { homesSeen.${home.name} = true; };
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

  # Exercise the 6 mesh-deployment kits, `ports` sink, and `std.lib` locality/LB/secret helpers.
  meshFleet = yen.eval (
    { yen, ... }:
    {
      imports = [
        std.modules.all
        std.kits.tailscale
        std.kits.caddy
        std.kits.replicated
        std.kits.agenix
        std.kits.deploy-user
        std.kits.hardening
      ];

      yen.host.db = {
        addr = "prod-db";
        system = yen.system.x86_64-linux;
      };
      yen.host.app = {
        addr = "prod-app";
        system = yen.system.x86_64-linux;
      };
      yen.host.edge = {
        addr = "prod-edge";
        system = yen.system.x86_64-linux;
      };

      yen.assemblies.mesh = yen.kits.tailscale {
        peer = {
          at = yen.kinds.host;
          settings = {
            hostPrefix = "prod-";
            openFirewall = true;
            trustInterface = true;
            loginServer = "https://headscale.example.org";
            enableResolved = true;
          };
        };
      };

      yen.assemblies.deploy = yen.kits.deploy-user {
        target = {
          at = yen.kinds.host;
          settings.authorizedKeys = [ "ssh-ed25519 AAAAC3Nza-op" ];
        };
      };

      yen.assemblies.hardening-internal = yen.kits.hardening {
        machine = {
          at = [
            yen.host.db
            yen.host.app
          ];
          settings = {
            blockImds = true;
            encryptedSwapOnly = true;
            kernelNetwork = true;
            zramSwap = true;
            denyPublicTcp = true;
          };
        };
      };

      yen.assemblies.hardening-edge = yen.kits.hardening {
        machine = {
          at = yen.host.edge;
          settings = {
            blockImds = true;
            encryptedSwapOnly = true;
            kernelNetwork = true;
            zramSwap = true;
            denyPublicTcp = false;
          };
        };
      };

      yen.assemblies.api = yen.kits.replicated {
        worker = {
          at = yen.host.app;
          settings = {
            basePort = 3000;
            replicas = 3;
            balanceInterface = "tailscale0";
            harden = true;
            secretFiles = [ ./default.nix ];
            mkUnit =
              { index, port, ... }:
              {
                description = "API replica ${toString index}";
                serviceConfig.ExecStart = "/bin/api --port ${toString port}";
              };
          };
        };
      };

      yen.assemblies.files = yen.kits.replicated {
        worker = {
          at = yen.host.app;
          settings = {
            basePort = 5000;
            replicas = 2;
            containerPort = 5000;
            containerHostNetwork = false;
            secretFiles = [ ./default.nix ];
            mkContainer =
              { port, ... }:
              {
                image = "ghcr.io/example/files:1";
                environment.PORT = toString port;
              };
          };
        };
      };

      yen.assemblies.web = yen.kits.replicated {
        worker = {
          at = yen.host.edge;
          settings = {
            basePort = 8080;
            replicas = 1;
            mkUnit =
              { port, ... }:
              {
                serviceConfig.ExecStart = "/bin/web --port ${toString port}";
              };
          };
        };
      };

      yen.assemblies.ingress = yen.kits.caddy {
        edge = {
          at = yen.host.edge;
          settings = {
            domain = "app.example.org";
            email = "ops@example.org";
            openFirewall = true;
          };
        };
        backend = {
          at = [
            yen.host.app
            yen.host.edge
          ];
          settings.routes = [
            {
              machine = yen.host.app;
              port = 3000;
              pathPrefix = "/api";
              stripPrefix = true;
            }
            {
              machine = yen.host.app;
              port = 5000;
              pathPrefix = "/files";
            }
            {
              machine = yen.host.edge;
              port = 8080;
            }
          ];
        };
      };

      yen.aspects.app-secrets = {
        at = [
          yen.host.db
          yen.host.app
        ];
        secrets = {
          db-creds = {
            file = ./default.nix;
          };
        };
      };
      yen.aspects.edge-secrets = {
        at = [
          yen.host.app
          yen.host.edge
        ];
        secrets = {
          jwt = {
            file = ./default.nix;
          };
        };
      };

      yen.assemblies.secrets = yen.kits.agenix {
        host = {
          at = yen.kinds.host;
          settings.hostKeys = [
            {
              machine = yen.host.db;
              publicKey = "ssh-ed25519 db-key";
            }
            {
              machine = yen.host.app;
              publicKey = "ssh-ed25519 app-key";
            }
          ];
        };
        vault = {
          at = yen.root;
          settings.operators = [ "ssh-ed25519 op-key" ];
        };
      };

      yen.aspects.mesh-out = {
        at = yen.kinds.host;
        out =
          { scope, sinks, ... }:
          {
            fw.${scope.name} =
              (t.firewallModule { from = yen.kinds.machine.sinks.firewall; } { inherit sinks; })
              .networking.firewall;
            ports.${scope.name} = sinks.ports;
            services.${scope.name} = sinks.services;
          };
      };
    }
  );

  appMeshMods = map (m: evalMod (b.head m.imports)) (meshFleet.reduced.nixos."host:app" or [ ]);
  edgeMeshMods = map (m: evalMod (b.head m.imports)) (meshFleet.reduced.nixos."host:edge" or [ ]);
  dbMeshMods = map (m: evalMod (b.head m.imports)) (meshFleet.reduced.nixos."host:db" or [ ]);

  caddyExtra =
    (b.head (b.filter (m: m ? services && m.services ? caddy) edgeMeshMods))
    .services.caddy.virtualHosts."app.example.org".extraConfig;
  appServices = b.foldl' (acc: m: acc // (m.systemd.services or { })) { } appMeshMods;
  appContainers = b.foldl' (
    acc: m: acc // (m.virtualisation.oci-containers.containers or { })
  ) { } appMeshMods;
  appNftTables = b.foldl' (acc: m: acc // (m.networking.nftables.tables or { })) { } appMeshMods;

  portConflictFleet = yen.eval (
    { yen, ... }:
    {
      imports = [
        std.modules.all
        std.kits.replicated
      ];
      yen.host.app = { };
      yen.assemblies.a = yen.kits.replicated {
        worker = {
          at = yen.host.app;
          settings = {
            basePort = 3000;
            replicas = 2;
          };
        };
      };
      yen.assemblies.b = yen.kits.replicated {
        worker = {
          at = yen.host.app;
          settings = {
            basePort = 3001;
            replicas = 1;
          };
        };
      };
    }
  );

  publicPortLeakFleet = yen.eval (
    { yen, ... }:
    {
      imports = [
        std.modules.all
        std.kits.hardening
        std.kits.caddy
      ];
      yen.host.app.addr = "10.0.0.2";
      yen.assemblies.hard = yen.kits.hardening {
        machine = {
          at = yen.host.app;
          settings.denyPublicTcp = true;
        };
      };
      yen.assemblies.web = yen.kits.caddy {
        edge = {
          at = yen.host.app;
          settings = {
            domain = "x.example.org";
            openFirewall = true;
          };
        };
      };
    }
  );

  missingAgenixKeyFleet = yen.eval (
    { yen, ... }:
    {
      imports = [
        std.modules.all
        std.kits.agenix
      ];
      yen.host.app = { };
      yen.aspects.s = {
        at = yen.host.app;
        secrets.db.file = ./default.nix;
      };
      yen.assemblies.secrets = yen.kits.agenix {
        host = {
          at = yen.host.app;
          settings.requireKey = true;
        };
      };
    }
  );

  badReplicatedFleet = yen.eval (
    { yen, ... }:
    {
      imports = [
        std.modules.all
        std.kits.replicated
      ];
      yen.host.app = { };
      yen.assemblies.bad = yen.kits.replicated {
        worker = {
          at = yen.host.app;
          settings = {
            basePort = 8000;
            replicas = -1;
            mkUnit = { port, ... }: { };
            mkContainer = { port, ... }: { };
          };
        };
      };
    }
  );

  badCaddyBackendFleet = yen.eval (
    { yen, ... }:
    {
      imports = [
        std.modules.all
        std.kits.caddy
      ];
      yen.host.edge.addr = "10.0.0.1";
      yen.host.app.addr = "10.0.0.2";
      yen.assemblies.web = yen.kits.caddy {
        edge = {
          at = yen.host.edge;
          settings.domain = "x.example.org";
        };
        backend = {
          at = yen.host.app;
          settings.routes = [
            {
              machine = yen.host.edge;
              port = 8080;
            }
          ];
        };
      };
    }
  );

  peerLocalityCheck =
    (
      m1: m2:
      t.peerHost {
        machine = m1;
        peer = {
          scope = m1;
          exports.host = "prod-app";
        };
      } == "127.0.0.1"
      &&
        t.peerHost {
          machine = m1;
          peer = {
            scope = m2;
            exports.host = "prod-db";
          };
        } == "prod-db"
      &&
        t.peerUpstreams {
          machine = m1;
          peers = [
            {
              scope = m1;
              exports = {
                basePort = 3000;
                replicas = 2;
              };
            }
            {
              scope = m2;
              exports = {
                host = "prod-app";
                basePort = 4000;
                replicas = 2;
              };
            }
          ];
          expandReplicas = true;
        } == [
          "127.0.0.1:3000"
          "127.0.0.1:3001"
          "prod-app:4000"
          "prod-app:4001"
        ]
    )
      meshFleet.inventory.host.app
      meshFleet.inventory.host.db;

  nftablesLbCheck =
    (t.nftablesLb {
      name = "api";
      basePort = 3000;
      replicas = 3;
      interface = "tailscale0";
    }).networking.nftables.tables.yen_lb_api.content;

  secretHashesCheck = t.secretHashes {
    files = [
      ./default.nix
      ./nonexistent-secret-file.age
    ];
  };

  nixosModuleFleet = yen.eval (
    { yen, ... }:
    {
      imports = [
        std.modules.nixos
        std.kits.sshd
      ];
      yen.channel.main.nixpkgs = {
        lib.nixosSystem = args: args;
        legacyPackages.x86_64-linux = {
          marker = "shared-pkgs";
        };
      };
      yen.user.vic = { };
      yen.host.h1 = {
        channel = yen.channel.main;
        sharedPkgs = true;
        users = [ yen.user.vic ];
      };
      yen.host.h2 = {
        channel = yen.channel.main;
        sharedPkgs = false;
      };
      yen.assemblies.ssh = yen.kits.sshd {
        server.at = yen.kinds.host;
      };
      yen.aspects.res = {
        at = yen.host.h1;
        firewall.tcp = [ 80 ];
        persist.directories = [ "/srv/data" ];
        caches = {
          url = "https://cache.test";
          publicKey = "cache.test:AAAA";
        };
        unfree = [ "hello" ];
      };
      yen.aspects.user-hm = {
        at = yen.kinds.user;
        hm.programs.git.enable = true;
      };
      yen.aspects.pkgs-helper-probe = {
        at = yen.host.h1;
        out = { host, ... }: { h1PkgsMarker = (yen.helpers.pkgsFor host).marker or null; };
      };
    }
  );

  reboundSshdFleet = yen.eval (
    { yen, ... }:
    {
      imports = [ std.kits.sshd ];
      yen.kinds.root.spawns.box = _: yen.box;
      yen.kinds.box.sinks = {
        myNixos = {
          reduce = yen.reduce.modules;
          into.out = { box, myNixos, ... }: {
            nixos.${box.name} = map evalMod (map (m: b.head m.imports) myNixos);
          };
        };
        myFw = {
          reduce = yen.reduce.list;
          into.out = { box, myFw, ... }: { fw.${box.name} = myFw; };
        };
      };
      yen.box.b1 = { };
      yen.assemblies.ssh =
        yen.kits.sshd.bind
          {
            nixos = yen.kinds.box.sinks.myNixos;
            firewall = yen.kinds.box.sinks.myFw;
          }
          {
            server = {
              at = yen.box.b1;
              settings = {
                port = 2222;
                openFirewall = true;
              };
            };
          };
    }
  );

  h1NixosMods = map evalMod (
    b.concatMap (m: m.imports or [ m ]) nixosModuleFleet.out.nixosConfigurations.h1.modules
  );

  stubNixpkgs = {
    lib.nixosSystem = args: args;
    legacyPackages = {
      x86_64-linux.marker = "x86_64-pkgs";
      aarch64-darwin.marker = "aarch64-darwin-pkgs";
    };
  };

  stubHomeManager = {
    nixosModules.home-manager = {
      marker = "hm-base-module";
    };
    lib.homeManagerConfiguration = args: args;
  };

  stubDarwin = {
    lib.darwinSystem = args: args;
  };

  nixosFallbackFleet = yen.eval {
    args = {
      nixpkgs = stubNixpkgs;
      home-manager = stubHomeManager;
      nix-darwin = stubDarwin;
    };
    modules = [
      std.modules.nixos
      (
        { yen, ... }:
        {
          yen.user.vic = { };
          yen.user.bob = { };
          yen.user.eve.homeMode = yen.homeMode.standalone;

          yen.host.multi.users = [
            yen.user.vic
            yen.user.bob
          ];
          yen.host.bare.users = [ yen.user.eve ];
          yen.home."vic@cloud".user = yen.user.vic;
          yen.mac.book.system = yen.system.aarch64-darwin;

          yen.aspects.user-hm = {
            at = yen.kinds.user;
            hm.programs.git.enable = true;
          };
          yen.aspects.home-hm = {
            at = yen.kinds.home;
            hm.programs.tmux.enable = true;
          };
          yen.aspects.mac-cfg = {
            at = yen.kinds.mac;
            darwin.system.defaults.dock.autohide = true;
          };
        }
      )
    ];
  };

  nixosPureNoInputsFleet = yen.eval [
    std.modules.nixos
    (
      { yen, ... }:
      {
        yen.user.vic = { };
        yen.host.h1.users = [ yen.user.vic ];
        yen.home."vic@cloud".user = yen.user.vic;
        yen.mac.book = { };
      }
    )
  ];

  multiNixosMods = map evalMod (
    b.concatMap (m: m.imports or [ m ]) (
      (nixosFallbackFleet.out.nixosConfigurations.multi or { }).modules or [ ]
    )
  );
  bareNixosMods = map evalMod (
    b.concatMap (m: m.imports or [ m ]) (
      (nixosFallbackFleet.out.nixosConfigurations.bare or { }).modules or [ ]
    )
  );
  countHmBase =
    mods:
    b.length (
      b.filter (m: b.any (imp: (imp.marker or null) == "hm-base-module") (m.imports or [ ])) mods
    );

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
    homeWallBlocksNixosLeak =
      !(b.any (m: m ? services && m.services ? evilLeak) nasMods)
      && (homelabFleet.out.homesSeen."vic@cloud" or false)
      && b.length (homelabFleet.reduced.hm."home:vic@cloud" or [ ]) > 0;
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
    meshFleetOk = meshFleet.ok;
    tailscaleTrustedAndUdpCollected =
      meshFleet.out.fw.app.allowedUDPPorts == [ 41641 ]
      && meshFleet.out.fw.app.trustedInterfaces == [ "tailscale0" ]
      && meshFleet.out.fw.app.allowedTCPPorts == [ ]
      && b.any (
        m:
        m ? services
        && m.services ? tailscale
        && m.services.tailscale.enable
        && m.services ? resolved
        && m.services.resolved.enable
      ) appMeshMods
      &&
        b.sort b.lessThan meshFleet.out.fw.edge.allowedTCPPorts == [
          80
          443
        ];
    caddyLocalityAndOrder =
      b.match ".*reverse_proxy http://prod-app:3000.*" caddyExtra != null
      && b.match ".*reverse_proxy http://127\\.0\\.0\\.1:8080.*" caddyExtra != null
      && b.match ".*uri strip_prefix /api.*" caddyExtra != null;
    replicatedSystemdContainerAndNftables =
      appServices ? api-1
      && appServices ? api-2
      && appServices ? api-3
      && appServices.api-1.serviceConfig.DynamicUser
      && b.length appServices.api-1.restartTriggers == 1
      && appContainers ? files-1
      && appContainers ? files-2
      && appContainers.files-1.ports == [ "5000:5000" ]
      && appServices ? "podman-files-1"
      && appNftTables ? yen_lb_api
      && appNftTables ? yen_lb_files
      && appNftTables ? yen_imds_block;
    agenixTopologyScopedAndPending =
      meshFleet.out.agenixRecipients."db-creds.age".publicKeys == [
        "ssh-ed25519 op-key"
        "ssh-ed25519 app-key"
        "ssh-ed25519 db-key"
      ]
      &&
        meshFleet.out.agenixRecipients."jwt.age".publicKeys == [
          "ssh-ed25519 op-key"
          "ssh-ed25519 app-key"
        ]
      && meshFleet.out.agenixPendingHosts == [ "edge" ]
      && b.any (m: m ? age && m.age.secrets ? db-creds) dbMeshMods
      && !(b.any (m: m ? age && m.age.secrets ? jwt) dbMeshMods);
    deployUserScopedSudoWithoutWheel = b.any (
      m:
      m ? users
      && m.users.users ? deploy
      && !(b.elem "wheel" m.users.users.deploy.extraGroups)
      && m ? security
      && b.length m.security.sudo.extraRules == 1
    ) appMeshMods;
    portConflictDetected =
      !portConflictFleet.ok
      && b.any (e: (e.code or "") == "port-conflict" && (e.port or 0) == 3001) portConflictFleet.errors;
    hardeningDeniesPublicTcp =
      !publicPortLeakFleet.ok
      && b.any (e: b.match ".*denyPublicTcp.*" e.error != null) publicPortLeakFleet.errors;
    agenixRequireKeyEnforced =
      !missingAgenixKeyFleet.ok
      && b.any (e: b.match ".*hostKeys.*" e.error != null) missingAgenixKeyFleet.errors;
    replicatedRejectsNegativeAndDualMode = !badReplicatedFleet.ok;
    caddyRejectsMissingBackendRoute = !badCaddyBackendFleet.ok;
    stdLibLocalityLbAndSecretHashes =
      peerLocalityCheck
      && b.match ".*numgen inc mod 3 map.*" nftablesLbCheck != null
      && b.length secretHashesCheck == 1;
    stdModulesNixosAndSharedPkgs =
      nixosModuleFleet.ok
      && nixosModuleFleet.out.nixosConfigurations.h1.system == "x86_64-linux"
      && nixosModuleFleet.out.nixosConfigurations.h1.pkgs.marker == "shared-pkgs"
      && !(nixosModuleFleet.out.nixosConfigurations.h2 ? pkgs)
      && nixosModuleFleet.out.h1PkgsMarker == "shared-pkgs"
      && b.any (m: m ? networking && m.networking.firewall.allowedTCPPorts == [ 80 ]) h1NixosMods
      && b.any (
        m: m ? environment && m.environment.persistence."/persist".directories == [ "/srv/data" ]
      ) h1NixosMods
      && b.any (m: m ? nix && m.nix.settings.extra-substituters == [ "https://cache.test" ]) h1NixosMods
      && b.any (m: m ? nixpkgs && m.nixpkgs.config.allowUnfreePredicate { pname = "hello"; }) h1NixosMods
      && b.any (m: m ? home-manager && m.home-manager.users ? vic) h1NixosMods
      && b.any (m: m ? services && m.services ? openssh) h1NixosMods;
    reboundStdKitCustomSchema =
      reboundSshdFleet.ok
      && (b.head reboundSshdFleet.out.nixos.b1).services.openssh.ports == [ 2222 ]
      && reboundSshdFleet.out.fw.b1 == [ { tcp = [ 2222 ]; } ];
    caddyAndWireguardRecordDefaults =
      b.match ".*uri strip_prefix /files.*" caddyExtra == null
      && b.match ".*uri strip_prefix /api.*" caddyExtra != null
      && b.length wgPeersOnWeb == 1
      && (b.head wgPeersOnWeb).endpoint == "198.51.100.10:51820";
    stdNixosHmBaseOnceAndFallbackConfigs =
      nixosFallbackFleet.ok
      && nixosFallbackFleet.out ? nixosConfigurations
      && nixosFallbackFleet.out.nixosConfigurations ? multi
      && nixosFallbackFleet.out.nixosConfigurations ? bare
      && countHmBase multiNixosMods == 1
      && countHmBase bareNixosMods == 0
      && b.any (
        m: (m.home-manager.useGlobalPkgs or false) && (m.home-manager.useUserPackages or false)
      ) multiNixosMods
      && b.any (
        m: m ? home-manager && m.home-manager ? users && m.home-manager.users ? vic
      ) multiNixosMods
      && b.any (
        m: m ? home-manager && m.home-manager ? users && m.home-manager.users ? bob
      ) multiNixosMods
      && !(b.any (
        m: m ? home-manager && m.home-manager ? users && m.home-manager.users ? eve
      ) bareNixosMods)
      && nixosFallbackFleet.out ? homeConfigurations
      && nixosFallbackFleet.out.homeConfigurations ? "vic@cloud"
      && nixosFallbackFleet.out.homeConfigurations."vic@cloud".pkgs.marker == "x86_64-pkgs"
      && nixosFallbackFleet.out ? darwinConfigurations
      && nixosFallbackFleet.out.darwinConfigurations ? book
      && nixosFallbackFleet.out.darwinConfigurations.book.system == "aarch64-darwin"
      && nixosPureNoInputsFleet.ok
      && nixosPureNoInputsFleet.out == { };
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
