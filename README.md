# Yen

> Configure NixOS, Home Manager, Kubernetes, and Terraform from one verified pure-Nix fleet.

# Yen

**Yen** is a pure-Nix configuration and verification framework with zero external dependencies.
Write typed fleet data and small reactive modules in plain Nix.
Yen verifies cross-host rules and outputs NixOS, nix-darwin, Home Manager, Kubernetes, Terraform, or custom targets.

[Documentation](https://yen.oeiuwq.com/) · [Overview](https://yen.oeiuwq.com/start/overview/) · [Getting Started](https://yen.oeiuwq.com/start/getting-started/) · [A Fleet on One Page](https://yen.oeiuwq.com/start/one-page-fleet/) · [Sponsor vic](https://github.com/sponsors/vic)

## How Yen changes your Nix configuration

1. **Whole-fleet verification inspired by [Tupu](https://github.com/vic/tupu).** Every `at` selector and `yen.invariants` rule runs in one pure-Nix Datalog solver, catching cross-host mistakes before anything deploys.
2. **Bidirectional sinks inspired by [Cycle.js](https://cycle.js.org).** One feature configures both NixOS and Home Manager, lets users request host daemons upward, and isolates standalone homes with `wall = true`.
3. **Beyond NixOS and Home Manager.** The exact same typed model generates nix-darwin, microVMs, Kubernetes Deployments, Terraform JSON, and CI workflows.

Every kind, field, sink, aspect, kit, role, and enum is a typed Nix reference, never a string tag.

## Small example

```nix title="modules/fleet.nix"
{
  yen,
  at,
  types,
  reduce,
  ...
}:
let
  b = builtins;
in
{
  yen.kinds.env = { };
  yen.env.prod = { };
  yen.env.staging = { };

  yen.kinds.host = {
    fields = {
      env = yen.kinds.env;
      db = types.maybe yen.kinds.host;
      users = types.opt (types.listOf yen.kinds.user) [ ];
    };
    spawns.user =
      host:
      b.listToAttrs (
        map (u: {
          inherit (u) name;
          value = u;
        }) host.users
      );
    sinks = {
      nixos = {
        reduce = reduce.merge;
        into.out = { host, nixos, ... }: { nixos.${host.name} = nixos; };
      };
      hmUsers = {
        reduce = reduce.merge;
        into.out = { host, hmUsers, ... }: { hm.${host.name} = hmUsers; };
      };
    };
  };

  yen.kinds.user.sinks.hm = {
    reduce = reduce.merge;
    intoParent.hmUsers = { user, hm, ... }: { ${user.name} = hm; };
  };

  yen.kinds.root.spawns.host = _: yen.host;

  yen.user.alice = { };
  yen.host.pg.env = yen.env.prod;
  yen.host.web = {
    env = yen.env.prod;
    db = yen.host.pg;
    users = [ yen.user.alice ];
  };

  # Pointing web.db at pg installs PostgreSQL on pg automatically
  yen.aspects.postgres = {
    at = at.targetOf yen.kinds.host.fields.db at.any;
    nixos = {
      services.postgresql.enable = true;
      networking.firewall.allowedTCPPorts = [ 5432 ];
    };
  };

  # One feature configures both NixOS and Home Manager
  yen.aspects.dev-tools = {
    at = yen.kinds.host;
    nixos.virtualisation.docker.enable = true;
    on.user.hm.programs.zsh.shellAliases.d = "docker";
  };

  # Whole-fleet Datalog invariant: a host and its database must share an env
  yen.invariants.db-same-env =
    {
      H,
      D,
      E1,
      E2,
    }:
    {
      bad = H;
      pos = [
        (yen.facts.host.db H D)
        (yen.facts.host.env H E1)
        (yen.facts.host.env D E2)
      ];
      when = [ (E1.neq E2) ];
    };
}
```

Verify the fleet and inspect the evaluated config with `nix eval`:

```sh
nix eval .#yen.ok
nix eval .#nixos
nix eval .#hm
```

```nix title="nix eval .#nixos + .#hm"
{
  hm = {
    web = {
      alice = {
        programs = {
          zsh = {
            shellAliases = {
              d = "docker";
            };
          };
        };
      };
    };
  };
  nixos = {
    pg = {
      networking = {
        firewall = {
          allowedTCPPorts = [ 5432 ];
        };
      };
      services = {
        postgresql = {
          enable = true;
        };
      };
      virtualisation = {
        docker = {
          enable = true;
        };
      };
    };
    web = {
      virtualisation = {
        docker = {
          enable = true;
        };
      };
    };
  };
}
```

With `std.lib.nixos` wired in your flake (as in the `minimal` template), activate machines with standard Nix commands:

```sh
sudo nixos-rebuild switch --flake .#web
nix eval --json .#yen.check.violations
```

## Repository layout

| Path | Inputs | Purpose |
| :--- | :--- | :--- |
| `.` (`github:vic/yen`) | **0** | Core engine (`eval`, `mkFlake`, `at`, `types`, `reduce`, `cycle`, `datalog`, `graphs`) and starter templates |
| `std/` (`github:vic/yen?dir=std`) | **0** | Multi-platform topology (`machines`), resource protocol (`resources`), target builders (`targets`), and 9 kits |
| `agent/` (`github:vic/yen?dir=agent`) | **0** | Safe change staging (`stage`), capability grants (`grants`), trust floors (`floor`), patch programs (`program`), and `without` |
| `lean/` (`github:vic/yen?dir=lean`) | `nixpkgs` | Opt-in Lean 4 verifier (`yen-cert-check`) for `.#yen.check.lean`, deploy waves, and change relevance cones (zero Mathlib, zero `sorry`) |
| `docs/` (`github:vic/yen?dir=docs`) | `nixpkgs`, `home-manager` | Tested documentation fleet, Starlight site, CI devshell, and NixOS/Home Manager e2e checks |

## Quick start

Create a starter NixOS and Home Manager project from a template:

```sh
nix flake init -t github:vic/yen#minimal
# Also available: #noflake, #multi-platform, #kits-homelab, #non-nixos
```

Or evaluate directly without flakes:

```nix
let yen = import ./.; in yen.eval ./modules
```

Pass a directory directly to `yen.eval` or `yen.mkFlake`.
Yen loads every `*.nix` file recursively and skips `_`-prefixed files and folders.

## Running tests

```sh
nix develop ./docs -c ci
```

See [CONTRIBUTING.md](CONTRIBUTING.md) for coding standards, style rules, and pull request guidelines.

