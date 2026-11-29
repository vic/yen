# Yen

> Compose NixOS, Home Manager, macOS, Kubernetes, and Terraform from one verified pure-Nix fleet.

# Yen

**Yen** is a pure-Nix configuration and verification framework with zero external dependencies.
Describe your machines, users, and services once as typed Nix data.
Compose small self-contained feature modules for NixOS, Home Manager, macOS, Kubernetes, Terraform, or custom tools, and verify the whole fleet before building.

[Documentation](https://yen.oeiuwq.com/) · [Overview](https://yen.oeiuwq.com/start/overview/) · [Getting Started](https://yen.oeiuwq.com/start/getting-started/) · [Growing to a Multi-Host Fleet](https://yen.oeiuwq.com/start/one-page-fleet/) · [Sponsor vic](https://github.com/sponsors/vic)

## What Yen brings to your Nix setup

1. **Feature-first composition.** One module configures NixOS, Home Manager, firewall ports, `unfree`, and persistence together using [Cycle.js](https://cycle.js.org)-style dataflow.
2. **Whole-fleet verification.** Cross-host rules run in a pure-Nix [Tupu](https://github.com/vic/tupu)-inspired Datalog solver, checking IPs, environment boundaries, and service invariants before deployment.
3. **Decoupled reusable libraries and kits.** Separate generic modules and multi-host kits from personal host data, and share tool-agnostic sinks (like AI MCP servers or endpoints) across multiple tools.
4. **Multi-target by design.** The same typed model drives NixOS, nix-darwin, standalone Home Manager, MicroVMs, Kubernetes Deployments, Terraform JSON, and CI workflows.

Every host, user, sink, aspect, kit, and enum is a checked Nix reference rather than an unchecked string.

## Small example

```nix title="modules/fleet.nix"
{
  yen,
  std,
  at,
  types,
  ...
}:
{
  imports = [ std.modules.all ];

  # Add one fleet link (`db`) to the standard `host` schema.
  yen.kinds.host.fields.db = types.maybe yen.kinds.host;

  yen.user.alice.email = "alice@example.org";

  yen.host.pg.addr = "198.51.100.10";

  yen.host.web = {
    addr = "198.51.100.20";
    users = [ yen.user.alice ];
    db = yen.host.pg;
  };

  # Pointing `web.db = yen.host.pg` turns on PostgreSQL and port 5432 on `pg`.
  yen.aspects.postgres = {
    at = at.targetOf yen.kinds.host.fields.db at.any;
    nixos.services.postgresql.enable = true;
    firewall.tcp = [ 5432 ];
  };

  # One feature configures Docker on NixOS and Alice's shell alias in Home Manager.
  yen.aspects.dev-docker = {
    at = yen.host.web;
    nixos.virtualisation.docker.enable = true;
    on.user.hm.programs.zsh.shellAliases.d = "docker";
  };
}
```

Verify the fleet and inspect the generated config with `nix eval`:

```sh
nix eval .#yen.ok
nix eval .#nixos
nix eval .#hm
```

```nix title="nix eval .#nixos + .#hm + .#firewall"
{
  firewall = {
    pg = [ 5432 ];
  };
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
      services = {
        postgresql = {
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

With `std.lib.nixos` wired in `flake.nix` (as in the `minimal` and `fleet` templates), activate machines with standard Nix commands:

```sh
sudo nixos-rebuild switch --flake .#web
nix eval --json .#yen.check.violations
```

## Repository layout

| Path | Inputs | Purpose |
| :--- | :--- | :--- |
| `.` (`github:vic/yen`) | **0** | Core engine (`eval`, `mkFlake`, `at`, `types`, `reduce`, `cycle`, `datalog`, `graphs`) and 6 starter templates |
| `std/` (`github:vic/yen?dir=std`) | **0** | Multi-platform topology (`machines`), shared resources (`resources`), target builders (`targets`), and 11 generic kits |
| `agent/` (`github:vic/yen?dir=agent`) | **0** | Safe change staging (`stage`), capability grants (`grants`), trust floors (`floor`), patch programs (`program`), and `without` |
| `lean/` (`github:vic/yen?dir=lean`) | `nixpkgs` | Opt-in Lean 4 verifier (`yen-cert-check`) for `.#yen.check.lean`, deploy waves, and change relevance cones (zero Mathlib, zero `sorry`) |
| `docs/` (`github:vic/yen?dir=docs`) | `nixpkgs`, `home-manager` | Tested documentation fleet, Starlight site, CI devshell, and NixOS/Home Manager e2e checks |

## Quick start

Create a starter NixOS and Home Manager project from a template:

```sh
nix flake init -t github:vic/yen#minimal
# Also available: #fleet, #noflake, #multi-platform, #kits-homelab, #non-nixos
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

