# Real NixOS (`nixpkgs.lib.nixosSystem`) + Home Manager (`home-manager.lib.homeManagerConfiguration`) e2e tests.
# Proves Yen partial arg-filling (`__functor`/`__functionArgs`), `yen.reduce.modules` diamond dedup,
# `home.wall` isolation, and `templates/minimal` all work end-to-end inside real NixOS & HM module evals!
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
            # Attempted OS leak stopped cleanly by `yen.kinds.home.wall = true`!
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
    home-wall-blocked-permit-root-leak =
      (workCfg.services.openssh.settings.PermitRootLogin or "no") != "yes";
    standalone-hm-evaluated =
      standaloneHmCfg.home.username == "vic" && standaloneHmCfg.programs.git.enable;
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
