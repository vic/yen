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
  #: Build one OS configuration per scope from the modules of the `from` sink, at `<output>.<scope.name>`.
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

  #: Build `nixosConfigurations.<name>` from the `from` sink. Takes the `std.lib.mkSystem` arguments.
  nixos = args: mkSystem ({ output = "nixosConfigurations"; } // args);
  #: Build `darwinConfigurations.<name>` from the `from` sink. Takes the `std.lib.mkSystem` arguments.
  darwin = args: mkSystem ({ output = "darwinConfigurations"; } // args);

  #: Build standalone `homeConfigurations.<name>` from the `from` sink with a per-system `pkgs`.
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
  #: Import the modules of a user sink into `home-manager.users.<user>` of the host.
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
  #: Import the `nixos` modules of a guest into `microvm.vms.<guest>.config` of its parent host.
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
  #: Build `terraformConfigurations.<name>` from the `from` sink with Terranix.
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

  #: Build `k8sConfigurations.<name>` from the `from` sink with a Kubernetes builder such as nixidy.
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

  #: Build a Neovim package at `<output>.<system>.<pkgName>` from the `from` sink with NVF or Nixvim.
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
  #: Make `deploy.nodes` for deploy-rs from built `configurations`, with one `system` profile each.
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

  # Each scope writes only its own node: a fleet-wide `meta` written per host would conflict.
  #: Make one colmena node per scope from the `from` sink; set `colmena.meta` once, at the root.
  colmena =
    {
      from,
      nodeSpecialArgs ? { },
    }:
    {
      scope,
      sinks,
      ...
    }:
    {
      colmena.${scope.name} = {
        imports = readSink from sinks;
      }
      // nodeSpecialArgs;
    };

  #: Map a list of systems (refs or names) to an attrset keyed by system name: `perSystem systems (name: sys: ...)`.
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
  #: Collect `{ tcp; udp; trustedInterfaces?; }` rules from the `from` sink into `networking.firewall`.
  firewallModule =
    {
      from,
    }:
    {
      sinks,
      ...
    }:
    (
      rules:
      (trusted: {
        networking.firewall = {
          allowedTCPPorts = b.concatMap (r: r.tcp or [ ]) rules;
          allowedUDPPorts = b.concatMap (r: r.udp or [ ]) rules;
        }
        // (if trusted != [ ] then { trustedInterfaces = trusted; } else { });
      })
        (b.concatMap (r: r.trustedInterfaces or [ ]) rules)
    )
      (readSink from sinks);

  # Collect `persist` resource sink (plain path strings or `{ directories?; files?; }`) into `environment.persistence`!
  #: Collect paths or `{ directories; files; }` from the `from` sink into `environment.persistence.<root>`.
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
  #: Collect `unfree`, `insecure`, and `overlays` sinks into one `nixpkgs` module (safe with `home-manager.useGlobalPkgs`).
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
  #: Collect `{ url; publicKey; }` entries from the `from` sink into `nix.settings` substituters and keys.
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
  #: Pass the entries of the `from` sink to `writer`, for flake-file generation.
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

  #: Build `devShells.<system>.<name>` with `mkShell` from the modules of the `from` sink.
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

  #: Resolve a peer address with loopback locality (`localAddr` when co-located on `machine`, else `peer.exports.host`, `peer.scope.addr`, or `peer.scope.name`).
  peerHost =
    {
      machine,
      peer,
      localAddr ? "127.0.0.1",
    }:
    if yen.same machine peer.scope then
      localAddr
    else if (peer.exports.host or null) != null then
      peer.exports.host
    else if (peer.scope.addr or null) != null then
      peer.scope.addr
    else
      peer.scope.name;

  #: Build locality-aware `host:port` upstream addresses for a list of peers, optionally expanding `replicas` ports.
  peerUpstreams =
    {
      machine,
      peers,
      port ? null,
      expandReplicas ? false,
      localAddr ? "127.0.0.1",
    }:
    b.concatMap (
      peer:
      (
        hostAddr:
        (
          base:
          (count: if base == null then [ ] else b.genList (i: "${hostAddr}:${toString (base + i)}") count) (
            if expandReplicas then peer.exports.replicas or 1 else 1
          )
        )
          (if port != null then port else peer.exports.basePort or peer.exports.port or null)
      )
        (peerHost {
          inherit machine peer localAddr;
        })
    ) peers;

  #: Generate an `nftables` kernel L4 round-robin `redirect` table across `basePort .. basePort + replicas - 1`.
  nftablesLb =
    {
      name,
      basePort,
      replicas,
      protocol ? "tcp",
      interface ? null,
      tablePrefix ? "yen_lb_",
    }:
    if replicas <= 1 then
      { }
    else
      (
        entries:
        (
          rule:
          (preroutingFilter: {
            networking.nftables = {
              enable = true;
              tables."${tablePrefix}${name}" = {
                family = "ip";
                content = ''
                  chain prerouting {
                    type nat hook prerouting priority dstnat; policy accept;
                    ${preroutingFilter}${rule}
                  }

                  chain output {
                    type nat hook output priority dstnat; policy accept;
                    ${rule}
                  }
                '';
              };
            };
          })
            (if interface != null then "iifname \"${interface}\" " else "")
        )
          "${protocol} dport ${toString basePort} redirect to :numgen inc mod ${toString replicas} map { ${entries} }"
      )
        (b.concatStringsSep ", " (b.genList (i: "${toString i} : ${toString (basePort + i)}") replicas));

  #: Hash existing secret files on disk (`sha256`) for systemd `restartTriggers`.
  secretHashes =
    {
      files,
    }:
    map (f: b.hashFile "sha256" f) (b.filter b.pathExists files);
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
    peerHost
    peerUpstreams
    nftablesLb
    secretHashes
    ;
}
