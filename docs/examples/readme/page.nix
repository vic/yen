# Generates root `README.md` directly from the docs Yen fleet.
{
  yen,
  yenPkg,
  ...
}:
let
  d = yen.helpers.docs;
  demo = yenPkg.eval ./_files;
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
      pg-got-postgres = demo.out.nixos.pg.services.postgresql.enable;
      web-got-docker-and-hm-alias =
        demo.out.nixos.web.virtualisation.docker.enable
        && demo.out.hm.web.alice.programs.zsh.shellAliases.d == "docker";
    };
    body = ''
      # Yen

      **Yen** is a pure-Nix configuration and verification framework with zero external dependencies.
      Write typed fleet data and small reactive modules in plain Nix.
      Yen verifies cross-host rules and outputs NixOS, nix-darwin, Home Manager, Kubernetes, Terraform, or custom targets.

      [Documentation](https://yen.oeiuwq.com/) · [Overview](https://yen.oeiuwq.com/start/overview/) · [Getting Started](https://yen.oeiuwq.com/start/getting-started/) · [A Fleet on One Page](https://yen.oeiuwq.com/start/one-page-fleet/) · [Sponsor vic](https://github.com/sponsors/vic)

      ## How Yen changes your Nix configuration

      1. **Whole-fleet verification inspired by ${d.tupu}.** Every `at` selector and `yen.invariants` rule runs in one pure-Nix Datalog solver, catching cross-host mistakes before anything deploys.
      2. **Bidirectional sinks inspired by ${d.cyclejs}.** One feature configures both NixOS and Home Manager, lets users request host daemons upward, and isolates standalone homes with `wall = true`.
      3. **Beyond NixOS and Home Manager.** The exact same typed model generates nix-darwin, microVMs, Kubernetes Deployments, Terraform JSON, and CI workflows.

      Every kind, field, sink, aspect, kit, role, and enum is a typed Nix reference, never a string tag.

      ## Small example

      ${d.file ./_files/hello.nix "modules/fleet.nix"}

      Verify the fleet and inspect the evaluated config with `nix eval`:

      ```sh
      nix eval .#yen.ok
      nix eval .#nixos
      nix eval .#hm
      ```

      ${d.output "nix eval .#nixos + .#hm" demo.out}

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
    '';
  };
}
