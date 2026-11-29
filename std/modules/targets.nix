# Uniform target builders for NixOS, nix-darwin, Home Manager, MicroVM, Terranix, k8s, NVF,
# deploy-rs, colmena, nh, perSystem, files, flake-file, and devshell.
# Every builder takes SinkRefs (`from = yen.kinds.host.sinks.nixos`), never string sink names.
yen:
let
  b = builtins;

  readSink = from: sinks: sinks.${from.__sink.name} or [ ];

  sysName =
    scope:
    if b.isAttrs (scope.system or null) then scope.system.name else scope.system or "x86_64-linux";

  # Uniform OS/target builder: `{ from; builder; system ? sysName; pkgs ? null; extraArgs ? {}; }`
  mkSystem =
    {
      from,
      builder,
      output ? "nixosConfigurations",
      system ? sysName,
      pkgs ? null,
      extraArgs ? { },
    }:
    {
      scope,
      sinks,
      ...
    }:
    {
      ${output}.${scope.name} = builder (
        {
          system = system scope;
          modules = readSink from sinks;
        }
        // (if pkgs != null then { pkgs = pkgs (system scope); } else { })
        // (if extraArgs != { } then { specialArgs = extraArgs; } else { })
      );
    };

  nixos = args: mkSystem ({ output = "nixosConfigurations"; } // args);
  darwin = args: mkSystem ({ output = "darwinConfigurations"; } // args);

  homeManager =
    {
      from,
      builder,
      pkgs,
      system ? sysName,
      extraArgs ? { },
      output ? "homeConfigurations",
    }:
    {
      scope,
      sinks,
      ...
    }:
    {
      ${output}.${scope.name} = builder (
        {
          pkgs = pkgs (system scope);
          modules = readSink from sinks;
        }
        // (if extraArgs != { } then { extraSpecialArgs = extraArgs; } else { })
      );
    };

  # Embed user `home` sink modules into host NixOS/Darwin `home-manager.users.<user>`!
  hmIntoHost =
    {
      from,
    }:
    {
      user,
      sinks,
      ...
    }:
    {
      home-manager.users.${user.name}.imports = readSink from sinks;
    };

  # Embed guest `nixos` modules into parent host `microvm.vms.<guest>.config`!
  microvmGuest =
    {
      from,
    }:
    {
      guest,
      sinks,
      ...
    }:
    {
      microvm.vms.${guest.name}.config.imports = readSink from sinks;
    };

  # Non-NixOS builders (Terranix, Kubernetes/nixidy, NVF/Nixvim) — zero NixOS leakage!
  terranix =
    {
      from,
      builder,
      pkgs,
      system ? sysName,
      output ? "terraformConfigurations",
    }:
    {
      scope,
      sinks,
      ...
    }:
    {
      ${output}.${scope.name} = builder {
        pkgs = pkgs (system scope);
        modules = readSink from sinks;
      };
    };

  k8s =
    {
      from,
      builder,
      pkgs,
      system ? sysName,
      output ? "k8sConfigurations",
    }:
    {
      scope,
      sinks,
      ...
    }:
    {
      ${output}.${scope.name} = builder {
        pkgs = pkgs (system scope);
        modules = readSink from sinks;
      };
    };

  nvf =
    {
      from,
      builder,
      pkgs,
      system ? sysName,
      output ? "packages",
      pkgName ? "neovim",
    }:
    {
      scope,
      sinks,
      ...
    }:
    {
      ${output}.${system scope}.${pkgName} =
        (builder {
          pkgs = pkgs (system scope);
          modules = readSink from sinks;
        }).neovim;
    };

  # Deployment builders (`deploy-rs`, `colmena`, `perSystem`, `flakeFile`, `devshell`)
  deployRs =
    {
      configurations,
      activate,
      hostname ? (n: _: n),
      sshUser ? "root",
    }:
    {
      deploy.nodes = b.mapAttrs (name: cfg: {
        hostname = hostname name cfg;
        profiles.system = {
          user = "root";
          inherit sshUser;
          path = activate cfg;
        };
      }) configurations;
    };

  colmena =
    {
      from,
      nixpkgs,
      nodeSpecialArgs ? { },
    }:
    {
      scope,
      sinks,
      ...
    }:
    {
      colmena = {
        meta.nixpkgs = nixpkgs;
        ${scope.name} = {
          imports = readSink from sinks;
        }
        // nodeSpecialArgs;
      };
    };

  perSystem =
    systems: fn:
    b.listToAttrs (
      map (
        sys:
        (name: {
          inherit name;
          value = fn name sys;
        })
          (if b.isAttrs sys then sys.name else sys)
      ) systems
    );

  # Collect `firewall` resource sink into real NixOS `networking.firewall` module!
  firewallModule =
    {
      from,
    }:
    {
      sinks,
      ...
    }:
    (rules: {
      networking.firewall = {
        allowedTCPPorts = b.concatMap (r: r.tcp or [ ]) rules;
        allowedUDPPorts = b.concatMap (r: r.udp or [ ]) rules;
      };
    })
      (readSink from sinks);

  # Collect `persist` resource sink (plain path strings or `{ directories?; files?; }`) into `environment.persistence`!
  persistModule =
    {
      from,
      root ? "/persist",
    }:
    {
      sinks,
      ...
    }:
    (entries: {
      environment.persistence.${root} = {
        directories = b.concatMap (e: if b.isString e then [ e ] else e.directories or [ ]) entries;
        files = b.concatMap (e: if b.isString e then [ ] else e.files or [ ]) entries;
      };
    })
      (readSink from sinks);

  # Collect `unfree`, `insecure`, and `overlays` into a `nixpkgs` module (safe with `home-manager.useGlobalPkgs`)!
  nixpkgsModule =
    {
      unfreeFrom ? null,
      insecureFrom ? null,
      overlaysFrom ? null,
      respectGlobalPkgs ? false,
    }:
    {
      sinks,
      ...
    }:
    (
      allowed: insecure: ovs:
      (
        body:
        if !respectGlobalPkgs then
          body
        else
          args@{
            config ? { },
            ...
          }:
          if
            (config.submoduleSupport.enable or false) && (args.osConfig.home-manager.useGlobalPkgs or false)
          then
            { }
          else
            body
      )
        {
          nixpkgs =
            (if ovs != [ ] then { overlays = ovs; } else { })
            // (
              if allowed != [ ] || insecure != [ ] then
                {
                  config =
                    (
                      if allowed != [ ] then
                        { allowUnfreePredicate = pkg: b.elem (pkg.pname or pkg.name or "") allowed; }
                      else
                        { }
                    )
                    // (if insecure != [ ] then { permittedInsecurePackages = insecure; } else { });
                }
              else
                { }
            );
        }
    )
      (if unfreeFrom != null then readSink unfreeFrom sinks else [ ])
      (if insecureFrom != null then readSink insecureFrom sinks else [ ])
      (if overlaysFrom != null then readSink overlaysFrom sinks else [ ]);

  # Collect `caches` resource sink (`{ url; publicKey; }`) into `nix.settings`!
  cachesModule =
    {
      from,
    }:
    {
      sinks,
      ...
    }:
    (entries: {
      nix.settings = {
        extra-substituters = b.concatMap (e: if e ? url then [ e.url ] else [ ]) entries;
        extra-trusted-public-keys = b.concatMap (e: if e ? publicKey then [ e.publicKey ] else [ ]) entries;
      };
    })
      (readSink from sinks);

  # Collect `flakeFile` sink for flake-file generation
  flakeFile =
    {
      from,
      writer,
    }:
    {
      sinks,
      ...
    }:
    writer (readSink from sinks);

  devshell =
    {
      from,
      mkShell,
      pkgs,
      system ? sysName,
      name ? "default",
    }:
    {
      scope,
      sinks,
      ...
    }:
    {
      devShells.${system scope}.${name} = mkShell {
        pkgs = pkgs (system scope);
        modules = readSink from sinks;
      };
    };
in
{
  inherit
    mkSystem
    nixos
    darwin
    homeManager
    hmIntoHost
    microvmGuest
    terranix
    k8s
    nvf
    deployRs
    colmena
    perSystem
    firewallModule
    persistModule
    nixpkgsModule
    cachesModule
    flakeFile
    devshell
    ;
}
