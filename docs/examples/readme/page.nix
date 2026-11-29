# Generates root `README.md` directly from the docs Yen fleet.
{
  yen,
  yenPkg,
  std,
  ...
}:
let
  b = builtins;
  d = yen.helpers.docs;
  demo = yenPkg.eval {
    args = {
      inherit std;
    };
    modules = [
      ./_files
      d.stdOut
      (
        { yen, ... }:
        {
          yen.kinds.host.sinks.firewall.into.out =
            { host, firewall, ... }:
            if firewall == [ ] then
              { }
            else
              { firewall.${host.name} = b.concatMap (r: r.tcp or [ ]) firewall; };
        }
      )
    ];
  };
in
{
  yen.page.readme = {
    title = "Yen";
    section = yen.section.project;
    target = "README.md";
    readmeOnly = true;
    order = 1;
    summary = "Compose NixOS, Home Manager, macOS, Kubernetes, and Terraform from one verified pure-Nix fleet.";
    checks = {
      demo-ok = demo.ok;
      pg-got-postgres-and-port =
        demo.out.nixos.pg.services.postgresql.enable && demo.out.firewall.pg == [ 5432 ];
      web-got-docker-and-hm-alias =
        demo.out.nixos.web.virtualisation.docker.enable
        && demo.out.hm.web.alice.programs.zsh.shellAliases.d == "docker";
    };
    body = ''
      # Yen

      **Yen** is a pure-Nix configuration and verification framework with zero external dependencies.
      Describe your machines, users, and services once as typed Nix data.
      Compose small self-contained feature modules for NixOS, Home Manager, macOS, Kubernetes, Terraform, or custom tools, and verify the whole fleet before building.

      [Documentation](https://yen.oeiuwq.com/) · [Overview](https://yen.oeiuwq.com/start/overview/) · [Getting Started](https://yen.oeiuwq.com/start/getting-started/) · [Growing to a Multi-Host Fleet](https://yen.oeiuwq.com/start/one-page-fleet/) · [Sponsor vic](https://github.com/sponsors/vic)

      ## What Yen brings to your Nix setup

      1. **Feature-first composition.** One module configures NixOS, Home Manager, firewall ports, `unfree`, and persistence together using ${d.cyclejs}-style dataflow.
      2. **Whole-fleet verification.** Cross-host rules run in a pure-Nix ${d.tupu}-inspired Datalog solver, checking IPs, environment boundaries, and service invariants before deployment.
      3. **Decoupled reusable libraries and kits.** Separate generic modules and multi-host kits from personal host data, and share tool-agnostic sinks (like AI MCP servers or endpoints) across multiple tools.
      4. **Multi-target by design.** The same typed model drives NixOS, nix-darwin, standalone Home Manager, MicroVMs, Kubernetes Deployments, Terraform JSON, and CI workflows.

      Every host, user, sink, aspect, kit, and enum is a checked Nix reference rather than an unchecked string.

      ## Small example

      ${d.file ./_files/hello.nix "modules/fleet.nix"}

      Verify the fleet and inspect the generated config with `nix eval`:

      ```sh
      nix eval .#yen.ok
      nix eval .#nixos
      nix eval .#hm
      ```

      ${d.output "nix eval .#nixos + .#hm + .#firewall" demo.out}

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
    '';
  };
}
