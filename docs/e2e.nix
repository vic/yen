# Real NixOS (`nixpkgs.lib.nixosSystem`) + Home Manager (`home-manager.lib.homeManagerConfiguration`) e2e tests.
# Proves Yen partial arg-filling (`__functor`/`__functionArgs`), `yen.reduce.modules` diamond dedup,
# `home.intercept` (`yen.cycle.block`) isolation, `std.modules.nixos`, and `templates/minimal` all work end-to-end inside real NixOS & HM module evals!
{
  yen,
  std,
  nixpkgs,
  home-manager,
  rootDir,
}:
let
  b = builtins;
  pkgsFor = sys: nixpkgs.legacyPackages.${sys};

  # 1. Real `templates/minimal` NixOS + embedded Home Manager evaluation!
  minimalRes = yen.eval {
    args = {
      inputs = {
        inherit nixpkgs home-manager;
        yen-std = std;
      };
      inherit (nixpkgs) lib;
    };
    modules = rootDir + "/templates/minimal/modules";
  };

  laptopCfg = minimalRes.out.nixosConfigurations.laptop.config;

  # 1b. Real `templates/fleet` NixOS + embedded Home Manager + separated Datalog `access.nix`!
  fleetTemplateRes = yen.eval {
    args = {
      inputs = {
        inherit nixpkgs home-manager;
        yen-std = std;
      };
      inherit std;
    };
    modules = rootDir + "/templates/fleet/modules";
  };
  officeCfg = fleetTemplateRes.out.nixosConfigurations.office.config;
  qaBoxCfg = fleetTemplateRes.out.nixosConfigurations.qa-box.config;

  # 2. Real NixOS partial arg-filling (`{ host, lib, config, ... }:`) + diamond `yen.reduce.modules` dedup + standalone HM!
  richRes = yen.eval {
    args = {
      inputs = {
        inherit nixpkgs home-manager;
        yen-std = std;
      };
      inherit (nixpkgs) lib;
    };
    modules = [
      std.modules.all
      std.kits.sshd
      (
        {
          yen,
          ...
        }:
        {
          yen.user.vic.email = "vic@example.org";

          yen.host.work = {
            system = yen.system.x86_64-linux;
            addr = "10.0.0.50";
            users = [ yen.user.vic ];
          };

          yen.home."vic@work" = {
            user = yen.user.vic;
            on = yen.host.work;
            system = yen.system.x86_64-linux;
          };

          yen.assemblies.ssh = yen.kits.sshd {
            server = {
              at = yen.host.work;
              settings.openFirewall = true;
            };
          };

          # Diamond aspect graph: both `branch-a` and `branch-b` use `shared-pkg`!
          yen.aspects.shared-pkg = {
            nixos =
              { host, lib, ... }:
              {
                networking.hostName = lib.mkDefault host.name;
                environment.variables.YEN_E2E_SHARED = "1";
                # List append would duplicate if `yen.reduce.modules` did not dedup!
                networking.search = [ "yen.internal" ];
              };
          };
          yen.aspects.branch-a = {
            at = yen.host.work;
            use = [ yen.aspects.shared-pkg ];
          };
          yen.aspects.branch-b = {
            at = yen.host.work;
            use = [ yen.aspects.shared-pkg ];
          };

          yen.aspects.work-base = {
            at = yen.host.work;
            nixos =
              { config, ... }:
              {
                system.stateVersion = "25.05";
                # Without a root filesystem and a boot loader the toplevel throws its assertions.
                fileSystems."/" = {
                  device = "/dev/disk/by-label/nixos";
                  fsType = "ext4";
                };
                boot.loader.grub.devices = [ "nodev" ];
                environment.variables.YEN_HOST_MIRROR = config.networking.hostName;
              };
          };

          yen.aspects.standalone-vic = {
            at = yen.kinds.home;
            hm =
              { home, ... }:
              {
                home.username = home.user.name;
                home.homeDirectory = "/home/${home.user.name}";
                home.stateVersion = "25.05";
                programs.git.enable = true;
              };
            # Attempted OS leak stopped cleanly by `yen.kinds.home.intercept` (`yen.cycle.block`)!
            nixos.services.openssh.settings.PermitRootLogin = "yes";
          };

          yen.kinds.host.sinks.firewall.into.nixos = std.lib.firewallModule {
            from = yen.kinds.machine.sinks.firewall;
          };

          yen.kinds.host.sinks.nixos.into.out = std.lib.nixos {
            from = yen.kinds.host.sinks.nixos;
            builder = nixpkgs.lib.nixosSystem;
          };

          yen.kinds.home.sinks.hm.into.out = std.lib.homeManager {
            from = yen.kinds.home.sinks.hm;
            builder = home-manager.lib.homeManagerConfiguration;
            pkgs = pkgsFor;
          };
        }
      )
    ];
  };

  workCfg = richRes.out.nixosConfigurations.work.config;
  standaloneHmCfg = richRes.out.homeConfigurations."vic@work".config;

  # 3. Real NixOS e2e for the 6 mesh-deployment kits (`tailscale`, `caddy`, `replicated`, `deploy-user`, `hardening`, `sshd`).
  meshE2eRes = yen.eval {
    args = {
      inputs = {
        inherit nixpkgs;
        yen-std = std;
      };
    };
    modules = [
      std.modules.all
      std.kits.tailscale
      std.kits.caddy
      std.kits.replicated
      std.kits.deploy-user
      std.kits.hardening
      std.kits.sshd
      (
        { yen, ... }:
        {
          yen.host.node = {
            system = yen.system.x86_64-linux;
            addr = "prod-node";
          };

          yen.assemblies.mesh = yen.kits.tailscale {
            peer = {
              at = yen.host.node;
              settings = {
                hostPrefix = "prod-";
                openFirewall = true;
                trustInterface = true;
                enableResolved = true;
              };
            };
          };

          yen.assemblies.ssh = yen.kits.sshd {
            server = {
              at = yen.host.node;
              settings.settings = {
                PasswordAuthentication = false;
                PermitRootLogin = "no";
              };
            };
          };

          yen.assemblies.deploy = yen.kits.deploy-user {
            target = {
              at = yen.host.node;
              settings.authorizedKeys = [ "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAI" ];
            };
          };

          yen.assemblies.hard = yen.kits.hardening {
            machine = {
              at = yen.host.node;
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
              at = yen.host.node;
              settings = {
                basePort = 3000;
                replicas = 2;
                balanceInterface = "tailscale0";
                harden = true;
                mkUnit =
                  { port, ... }:
                  {
                    description = "API on ${toString port}";
                    wantedBy = [ "multi-user.target" ];
                    serviceConfig.ExecStart = "/bin/true";
                  };
              };
            };
          };

          yen.assemblies.oci = yen.kits.replicated {
            worker = {
              at = yen.host.node;
              settings = {
                basePort = 5000;
                replicas = 2;
                containerPort = 5000;
                containerHostNetwork = false;
                mkContainer =
                  { port, ... }:
                  {
                    image = "ghcr.io/example/worker:1";
                    environment.PORT = toString port;
                  };
              };
            };
          };

          yen.assemblies.edge = yen.kits.caddy {
            edge = {
              at = yen.host.node;
              settings = {
                domain = "edge.example.org";
                openFirewall = true;
              };
            };
            backend = {
              at = yen.host.node;
              settings.routes = [
                {
                  machine = yen.host.node;
                  port = 3000;
                  pathPrefix = "/api";
                  stripPrefix = true;
                }
              ];
            };
          };

          yen.aspects.node-base = {
            at = yen.host.node;
            nixos = {
              system.stateVersion = "25.05";
              fileSystems."/" = {
                device = "/dev/disk/by-label/nixos";
                fsType = "ext4";
              };
              boot.loader.grub.devices = [ "nodev" ];
              virtualisation.podman.enable = true;
            };
          };

          yen.kinds.host.sinks.firewall.into.nixos = std.lib.firewallModule {
            from = yen.kinds.machine.sinks.firewall;
          };

          yen.kinds.host.sinks.nixos.into.out = std.lib.nixos {
            from = yen.kinds.host.sinks.nixos;
            builder = nixpkgs.lib.nixosSystem;
          };
        }
      )
    ];
  };

  meshNodeCfg = meshE2eRes.out.nixosConfigurations.node.config;

  # 4. Zero-boilerplate `std.modules.nixos` end-to-end with multi-user embedded HM + standalone `homeConfigurations`!
  stdNixosE2eRes = yen.eval {
    args = {
      inputs = {
        inherit nixpkgs home-manager;
      };
    };
    modules = [
      std.modules.nixos
      std.kits.sshd
      (
        { yen, ... }:
        {
          yen.user.alice.groups = [ "wheel" ];
          yen.user.bob = { };

          yen.host.box = {
            system = yen.system.x86_64-linux;
            users = [
              yen.user.alice
              yen.user.bob
            ];
          };

          yen.home."alice@box" = {
            user = yen.user.alice;
            on = yen.host.box;
            system = yen.system.x86_64-linux;
          };

          yen.assemblies.ssh = yen.kits.sshd {
            server = {
              at = yen.host.box;
              settings.openFirewall = true;
            };
          };

          yen.aspects.box-base = {
            at = yen.host.box;
            caches = {
              url = "https://cache.example.org";
              publicKey = "cache.example.org-1:AAAA";
            };
            nixos =
              { host, ... }:
              {
                system.stateVersion = "25.05";
                networking.hostName = host.name;
                fileSystems."/" = {
                  device = "/dev/disk/by-label/nixos";
                  fsType = "ext4";
                };
                boot.loader.grub.devices = [ "nodev" ];
              };
          };

          yen.aspects.user-hm = {
            at = yen.kinds.user;
            nixos =
              { user, ... }:
              {
                users.users.${user.name}.isNormalUser = true;
              };
            hm =
              { user, ... }:
              {
                home = {
                  username = user.name;
                  homeDirectory = "/home/${user.name}";
                  stateVersion = "25.05";
                };
                programs.git.enable = true;
              };
          };

          yen.aspects.standalone-home-hm = {
            at = yen.kinds.home;
            hm =
              { home, ... }:
              {
                home = {
                  username = home.user.name;
                  homeDirectory = "/home/${home.user.name}";
                  stateVersion = "25.05";
                };
                programs.tmux.enable = true;
              };
            # Blocked at `home.intercept` (`yen.cycle.block`) — must NOT reach `box`!
            nixos.services.openssh.settings.PermitRootLogin = "yes";
          };
        }
      )
    ];
  };

  stdNixosBoxCfg = stdNixosE2eRes.out.nixosConfigurations.box.config;
  stdNixosHmCfg = stdNixosE2eRes.out.homeConfigurations."alice@box".config;

  # Forces `drvPath` of every NixOS toplevel and Home Manager activation package an eval produced.
  # An empty set fails, so a page that stops producing configurations cannot pass silently.
  drvOk = p: (b.tryEval (b.isString p.drvPath)).value;
  nixosDrvs =
    res:
    res.out.nixosConfigurations != { }
    && b.all (n: drvOk res.out.nixosConfigurations.${n}.config.system.build.toplevel) (
      b.attrNames res.out.nixosConfigurations
    );
  homeDrvs =
    res:
    b.all (n: drvOk res.out.homeConfigurations.${n}.activationPackage) (
      b.attrNames (res.out.homeConfigurations or { })
    );

  assertions = {
    all-minimal-nixos-drvpaths = nixosDrvs minimalRes;
    all-fleet-template-nixos-drvpaths = nixosDrvs fleetTemplateRes;
    all-rich-nixos-drvpaths = nixosDrvs richRes;
    all-rich-home-drvpaths = homeDrvs richRes;
    minimal-fleet-ok = minimalRes.ok;
    minimal-nixos-hostname = laptopCfg.networking.hostName == "laptop";
    minimal-nixos-state-version = laptopCfg.system.stateVersion == "25.05";
    minimal-embedded-hm-user = laptopCfg.home-manager.users.alice.home.username == "alice";
    fleet-template-ok =
      fleetTemplateRes.ok
      && officeCfg.users.users.alice.isNormalUser
      && officeCfg.users.users.bob.isNormalUser
      && officeCfg.users.users.carol.isNormalUser
      && qaBoxCfg.users.users.alice.isNormalUser
      && !(qaBoxCfg.users.users ? bob)
      && !(qaBoxCfg.users.users ? carol)
      && qaBoxCfg.home-manager.users.alice.programs.zsh.shellAliases.qa == "pytest";
    rich-fleet-ok = richRes.ok;
    partial-arg-filling-resolved-both-host-and-config =
      workCfg.networking.hostName == "work" && workCfg.environment.variables.YEN_HOST_MIRROR == "work";
    diamond-dedup-single-entry = workCfg.networking.search == [ "yen.internal" ];
    kit-sshd-and-firewall-wired-to-nixos =
      workCfg.services.openssh.enable && b.elem 22 workCfg.networking.firewall.allowedTCPPorts;
    home-intercept-blocked-permit-root-leak =
      (workCfg.services.openssh.settings.PermitRootLogin or "no") != "yes";
    standalone-hm-evaluated =
      standaloneHmCfg.home.username == "vic" && standaloneHmCfg.programs.git.enable;
    all-mesh-e2e-nixos-drvpaths = nixosDrvs meshE2eRes;
    mesh-e2e-ok =
      meshE2eRes.ok
      && meshNodeCfg.networking.hostName == "prod-node"
      && meshNodeCfg.services.tailscale.enable
      && b.elem "tailscale0" meshNodeCfg.networking.firewall.trustedInterfaces
      && b.elem 41641 meshNodeCfg.networking.firewall.allowedUDPPorts
      && b.elem 80 meshNodeCfg.networking.firewall.allowedTCPPorts
      && b.elem 443 meshNodeCfg.networking.firewall.allowedTCPPorts
      && meshNodeCfg.services.caddy.enable
      && meshNodeCfg.networking.nftables.enable
      && meshNodeCfg.networking.nftables.tables ? yen_lb_api
      && meshNodeCfg.networking.nftables.tables ? yen_lb_oci
      && meshNodeCfg.networking.nftables.tables ? yen_imds_block
      && meshNodeCfg.systemd.services ? api-1
      && meshNodeCfg.systemd.services ? api-2
      && meshNodeCfg.virtualisation.oci-containers.containers ? oci-1
      && meshNodeCfg.virtualisation.oci-containers.containers ? oci-2
      && meshNodeCfg.users.users.deploy.isNormalUser
      && meshNodeCfg.zramSwap.enable;
    all-std-nixos-e2e-drvpaths = nixosDrvs stdNixosE2eRes && homeDrvs stdNixosE2eRes;
    std-nixos-e2e-ok =
      stdNixosE2eRes.ok
      && stdNixosBoxCfg.networking.hostName == "box"
      && stdNixosBoxCfg.services.openssh.enable
      && b.elem 22 stdNixosBoxCfg.networking.firewall.allowedTCPPorts
      && b.elem "https://cache.example.org" stdNixosBoxCfg.nix.settings.extra-substituters
      && stdNixosBoxCfg.home-manager.useGlobalPkgs
      && stdNixosBoxCfg.home-manager.useUserPackages
      && stdNixosBoxCfg.home-manager.users.alice.programs.git.enable
      && stdNixosBoxCfg.home-manager.users.bob.programs.git.enable
      && (stdNixosBoxCfg.services.openssh.settings.PermitRootLogin or "no") != "yes"
      && stdNixosHmCfg.home.username == "alice"
      && stdNixosHmCfg.programs.tmux.enable;
  };

  failed = b.filter (k: !assertions.${k}) (b.attrNames assertions);
  total = b.length (b.attrNames assertions);
in
{
  inherit assertions failed;
  summary = {
    ok = failed == [ ];
    inherit total failed;
    passed = total - b.length failed;
  };
}
