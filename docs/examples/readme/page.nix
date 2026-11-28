# Generates root `README.md` directly from the docs Yen fleet.
{
  yen,
  yenPkg,
  ...
}:
let
  demo = yenPkg.eval (
    {
      yen,
      types,
      reduce,
      ...
    }:
    {
      yen.kinds.role = { };
      yen.role.web = { };
      yen.role.db = { };

      yen.kinds.host = {
        fields = {
          role = yen.kinds.role;
          inherit (types) port;
        };
        sinks.ports = {
          reduce = reduce.set;
          into.out =
            { host, ports, ... }:
            {
              ports.${host.name} = ports;
            };
        };
      };

      yen.kinds.root.spawns.host = _: yen.host;

      yen.host.edge = {
        role = yen.role.web;
        port = 443;
      };
      yen.host.pg = {
        role = yen.role.db;
        port = 5432;
      };

      yen.aspects.expose = {
        at = yen.kinds.host.where { role = yen.role.web; };
        ports = { host, ... }: host.port;
      };
    }
  );
in
{
  yen.page.readme = {
    title = "Yen";
    section = yen.section.project;
    target = "README.md";
    readmeOnly = true;
    order = 1;
    summary = "Pure-Nix reactive Datalog and Cycle.js configuration framework with zero dependencies.";
    checks = {
      demo-ok = demo.ok;
      edge-port-443 = demo.out.ports.edge == [ 443 ];
      pg-unexposed = !(demo.out.ports ? pg);
    };
    body = ''
      # Yen

      **Yen** is a pure-Nix reactive configuration framework with **zero external dependencies**.
      It unifies two ideas into one minimal engine:

      1. **Pure-Nix Datalog (`at`, `yen.relations`, `yen.invariants`)** — every `at` selector compiles directly into stratified, semi-naive Datalog rules with bound-first join planning, aggregates, well-founded 3-valued fallback, and proof trees (`explain`, `why`, `whyNot`).
      2. **Cycle.js reactive fixpoint (`sources -> sinks`)** — aspects, kits, and kinds are reactive components whose data flows **outward via typed sinks** and **inward via read-only sources**, with first-class interception (`yen.cycle.{wrap,compose,interceptTree,isolateSource,isolateSink,redirect,filterSink,wall,onBoundary}`).

      Everything is typed with **first-class references** — never string tags.

      ## Repository layout

      Yen ships as clean, decoupled flakes in one repository:

      | Path | Inputs | Purpose |
      | :--- | :--- | :--- |
      | `.` (`github:vic/yen`) | **0** | Core engine (`eval`, `mkFlake`, `at`, `types`, `reduce`, `cycle`, `datalog`, `graphs`), templates |
      | `std/` (`github:vic/yen?dir=std`) | **0** | Multi-platform topology (`machines`), resource protocol (`resources`), uniform target builders (`targets`), and composable kits (`sshd`, `borg`, `postgres`, `wireguard`, `monitoring`, `remote-builders`, `disko`, `facter`, `homelab`) |
      | `agent/` (`github:vic/yen?dir=agent`) | **0** | Safe change staging (`stage`), ref-typed capability grants (`grants`), trust floors (`floor`), patch programs (`program`), and counterfactual evaluation (`without`) |
      | `docs/` (`github:vic/yen?dir=docs`) | `nixpkgs`, `home-manager` | Tested documentation fleet (every page is a Yen instance) and NixOS/Home Manager e2e checks |

      ## Minimal example

      ```nix
      { yen, types, reduce, ... }:
      {
        # Data-only kind for enum values — refs, never strings
        yen.kinds.role = { };
        yen.role.web = { };
        yen.role.db = { };

        yen.kinds.host = {
          fields = {
            role = yen.kinds.role;
            port = types.port;
          };
          sinks.ports = {
            reduce = reduce.set;
            into.out = { host, ports, ... }: { ports.''${host.name} = ports; };
          };
        };

        yen.kinds.root.spawns.host = _: yen.host;

        yen.host.edge = { role = yen.role.web; port = 443; };
        yen.host.pg = { role = yen.role.db; port = 5432; };

        # `at` compiles straight into a Datalog rule
        yen.aspects.expose = {
          at = yen.kinds.host.where { role = yen.role.web; };
          ports = { host, ... }: host.port;
        };
      }
      ```

      ## Quick start

      Initialize a flake from a template:

      ```sh
      nix flake init -t github:vic/yen#minimal
      # Also available: #noflake, #multi-platform, #kits-homelab, #non-nixos
      ```

      Or evaluate directly with no flake at all:

      ```nix
      let yen = import ./.; in yen.eval ./modules
      ```

      ## Running tests

      ```sh
      # Core engine (zero inputs, < 2s)
      nix-instantiate --eval --strict --json ./tests/_run.nix -A summary

      # Standard library & kits (zero inputs)
      nix eval --json ".?dir=std#tests.summary"

      # Agent staging & trust governance (zero inputs)
      nix eval --json ".?dir=agent#tests.summary"

      # Documentation fleet & NixOS/Home Manager e2e checks
      nix-instantiate --eval --strict --json ./docs/default.nix -A tests.summary
      nix eval --json ".?dir=docs#tests.summary"
      ```

      ## Key capabilities

      - **No `import-tree` needed**: pass `./modules` directly to `yen.eval` or `yen.mkFlake`; Yen loads every `*.nix` recursively while skipping `_`-prefixed paths.
      - **Kind inheritance (`extends`)**: `host`, `mac`, and `guest` extend `machine` which extends `place`; `home` extends `place` with `wall = true` so OS sinks never leak out of standalone homes.
      - **Pure-Nix Datalog (`at.rule`, `yen.relations`, `yen.invariants`)**: write arbitrary N-ary relations, recursive reachability, aggregates (`count`, `sum`, `min`, `max`), and fleet-wide invariants with zero string syntax.
      - **Cycle.js interception (`yen.cycle`)**: wrap aspects, isolate or redirect sinks, intercept Tree Driver requests/responses, and enforce kind boundaries (`wall`, `onBoundary`).
      - **First-class kits & assemblies (`yen.kits`, `yen.assemblies`)**: declare typed settings, roles with cardinality, `exports`, `parts` composition, and isolated per-assembly `peers.<role>`.
      - **Fail-closed secrets & outputs**: `types.secret` recursively redacts sensitive fields with SHA-256 across JSON queries and Datalog facts; `result.out` and `result.flake` refuse to emit on errors or invariant violations.

      See [CONTRIBUTING.md](CONTRIBUTING.md) for coding standards and workflow rules.
    '';
  };
}
