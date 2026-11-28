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
    summary = "Pure-Nix configuration language with Datalog rules and reactive sinks, with zero external dependencies.";
    checks = {
      demo-ok = demo.ok;
      edge-port-443 = demo.out.ports.edge == [ 443 ];
      pg-unexposed = !(demo.out.ports ? pg);
    };
    body = ''
      # Yen

      **Yen** is a pure-Nix configuration framework with zero external dependencies.
      You write typed fleet data and small reactive modules in plain Nix.
      Yen checks your rules across every machine and outputs NixOS, nix-darwin, Home Manager, or custom targets.

      [Documentation](https://yen.oeiuwq.com/) · [Overview](https://yen.oeiuwq.com/start/overview/) · [Getting Started](https://yen.oeiuwq.com/start/getting-started/) · [A Fleet on One Page](https://yen.oeiuwq.com/start/one-page-fleet/) · [Sponsor vic](https://dendritic.oeiuwq.com/sponsor)

      ## Two ideas in one small engine

      1. **Pure-Nix Datalog inspired by ${d.tupu}.** Every `at` selector compiles to stratified Datalog rules alongside custom `yen.relations` and fleet-wide `yen.invariants`.
      2. **Reactive fixpoint inspired by ${d.cyclejs}.** Aspects emit values outward through typed sinks and read state inward through sources, with full `yen.cycle` interception.

      Every kind, field, sink, aspect, kit, role, and enum is a first-class Nix reference, never a string tag.

      ## Small example

      ${d.file ./_files/hello.nix "modules/hello.nix"}

      Evaluating this fleet gives:

      ${d.value demo.out}

      ## Repository layout

      | Path | Inputs | Purpose |
      | :--- | :--- | :--- |
      | `.` (`github:vic/yen`) | **0** | Core engine (`eval`, `mkFlake`, `at`, `types`, `reduce`, `cycle`, `datalog`, `graphs`) and starter templates |
      | `std/` (`github:vic/yen?dir=std`) | **0** | Multi-platform topology (`machines`), resource protocol (`resources`), target builders (`targets`), and 9 kits |
      | `agent/` (`github:vic/yen?dir=agent`) | **0** | Safe change staging (`stage`), capability grants (`grants`), trust floors (`floor`), patch programs (`program`), and `without` |
      | `docs/` (`github:vic/yen?dir=docs`) | `nixpkgs`, `home-manager` | Tested documentation fleet, Starlight site, CI devshell, and NixOS/Home Manager e2e checks |

      ## Quick start

      Create a starter project from a template:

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
      # Run all local checks inside the docs devshell
      nix develop ./docs -c engine-test
      nix develop ./docs -c std-test
      nix develop ./docs -c agent-test
      nix develop ./docs -c docs-test
      nix develop ./docs -c docs-e2e
      ```

      See [CONTRIBUTING.md](CONTRIBUTING.md) for coding standards, style rules, and pull request guidelines.
    '';
  };
}
