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
    summary = "Configure NixOS, Home Manager, Kubernetes, and Terraform from one verified pure-Nix fleet.";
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
      Write small self-contained feature modules that target hosts, Home Manager, macOS, Kubernetes, Terraform, or custom tools, and verify the whole fleet before anything builds.

      [Documentation](https://yen.oeiuwq.com/) · [Why Yen?](https://yen.oeiuwq.com/start/overview/) · [Your First Fleet](https://yen.oeiuwq.com/start/getting-started/) · [A Real Multi-Host Fleet](https://yen.oeiuwq.com/start/one-page-fleet/) · [Sponsor vic](https://github.com/sponsors/vic)

      ## What Yen solves over a custom Nix config

      1. **Stop editing four files per feature.** One module configures NixOS, Home Manager, firewall ports, `unfree`, and persistence together using ${d.cyclejs}-style dataflow.
      2. **Catch cross-host bugs before `nixos-rebuild`.** Whole-fleet rules run in a pure-Nix ${d.tupu}-inspired Datalog solver, blocking duplicate IPs, staging-to-prod leaks, and missing backups before anything deploys.
      3. **Share reusable libraries without forks.** Split generic modules and multi-host kits from personal host data, let consumers toggle features cleanly, and write shared sinks (like AI MCP servers or skills) once for multiple tools.
      4. **Go beyond NixOS.** The same verified fleet drives nix-darwin, standalone Home Manager, MicroVMs, Kubernetes Deployments, Terraform JSON, and CI workflows.

      Every host, user, sink, aspect, kit, and enum is a checked Nix reference, never a fragile string tag.

      ## Small example

      ${d.file ./_files/hello.nix "modules/fleet.nix"}

      Verify the fleet and inspect the generated config with `nix eval`:

      ```sh
      nix eval .#yen.ok
      nix eval .#nixos
      nix eval .#hm
      ```

      ${d.output "nix eval .#nixos + .#hm + .#firewall" demo.out}

      With `std.lib.nixos` wired in `flake.nix` (as in the `minimal` template), activate machines with standard Nix commands:

      ```sh
      sudo nixos-rebuild switch --flake .#web
      nix eval --json .#yen.check.violations
      ```

      ## Repository layout

      | Path | Inputs | Purpose |
      | :--- | :--- | :--- |
      | `.` (`github:vic/yen`) | **0** | Core engine (`eval`, `mkFlake`, `at`, `types`, `reduce`, `cycle`, `datalog`, `graphs`) and starter templates |
      | `std/` (`github:vic/yen?dir=std`) | **0** | Multi-platform topology (`machines`), shared resources (`resources`), target builders (`targets`), and 9 kits |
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
    '';
  };
}
