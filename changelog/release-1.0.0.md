# Yen 1.0.0 Release Notes & Migration Guide (`0.1.0` / `pvu` → `1.0.0`)

Yen 1.0.0 is a clean-slate redesign of the engine, standard library, agent governance tools, and documentation around two unified pure-Nix foundations:

- **One [Tupu](https://github.com/vic/tupu)-inspired Datalog engine** drives every `at` selector, reverse-ref join (`at.targetOf`), recursive `yen.relations`, and kit role match. It also powers aggregates (`count`, `sum`, `min`, `max`), Well-Founded Semantics (`undefined`), proofs, and `yen.invariants`.
- **One [Cycle.js](https://cycle.js.org)-inspired lazy `sources -> sinks` fixpoint** unifies declarative aspects, `cycle = sources: sinks` components, kind walls (`wall = true` + `passUp`), and `yen.cycle.*` middleware.

Core (`github:vic/yen`), standard library (`github:vic/yen?dir=std`), and agent governance (`github:vic/yen?dir=agent`) each keep **zero external flake inputs**.

---

## Highlights in 1.0.0

### Core engine

- **Zero `import-tree` glue:** pass a directory directly to `yen.mkFlake` or `yen.eval`. Yen walks every `*.nix` file in sorted order and skips `_`-prefixed paths automatically.

- **Built-in `.#yen` inspection handle:** `yen.mkFlake` attaches `.#yen` alongside your deployable outputs and `.#invalid-flake-errors`. Verify and query any flake with pure `nix eval`, without `query.nix` or `--impure`.

- **Strict ref-only model:** fixed choices are data-only kinds (`yen.kinds.gpu = { }; yen.gpu.nvidia = { };`). Every field, sink, aspect, kit, role, and relation is a checked Nix reference.

- **Kind inheritance (`extends`):** share fields, sinks, and sub-kind matching across `place -> machine -> linux -> { host, guest }` and `mac` without duplicating schemas.

- **First-class `yen.kits` & `yen.assemblies`:** build reusable multi-role protocols with `min`/`max` cardinality, `parts` sub-kit composition, and isolated `_member` peer exports.

### Reactivity, adoption & sub-flakes

- **Walled boundaries & [Cycle.js](https://cycle.js.org) middleware:** isolate standalone Home Manager with `wall = true` + `passUp`. Redirect guest `nixos` modules into containers with `cycle.redirect`, or transform sinks with `cycle.{isolateSink,filterSink,interceptTree}`.

- **Partial `__functionArgs` modules:** mix Yen args (`host`, `user`, `sinks`) with NixOS or Home Manager args (`pkgs`, `config`, `lib`) in one function. You can also import `.#yen.targets.<kind>.<name>.module` straight into an existing `nixosSystem` call.

- **Zero-dep `std/` & `agent/` sub-flakes:** `std/` ships multi-platform `machines`, `resources`, target builders (NixOS, Darwin, HM, MicroVM, Terranix, Kubernetes, NVF, deploy-rs, Colmena), and 9 kits. `agent/` ships `stage`, `grants`, `floor`, `program`, and `without`.

- **Opt-in `lean/` sub-flake (`github:vic/yen?dir=lean`):** the zero-Mathlib, zero-`sorry` Lean 4 binary (`yen-cert-check`) verifies `.#yen.check.lean`, deploy waves (`--waves`), and change relevance cones (`--change`). Core, `std/`, and `agent/` keep zero external inputs.

- **Six starter templates:** `default`/`minimal`, `noflake`, `multi-platform`, `kits-homelab`, and `non-nixos`.

---

## Moving from `0.1.0` (`pvu`) to `1.0.0`

### 1. Flake entrypoint (`mkFlake` + drop `import-tree`)

In `0.1.0`, `yen.lib.mkFlake` declared ad-hoc root sinks for `inputs`/`lib`/`resources` and required `import-tree`.
In `1.0.0`, `yen.mkFlake` takes an explicit `args` attrset and loads `./modules` directly. Both flake inputs (`inputs.yen`) and `flake = false` imports (`import inputs.yen`) expose the exact same top-level API.

```nix
# 0.1.0 (pvu)
{
  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    import-tree.url = "github:denful/import-tree";
    yen.url = "github:vic/yen";
  };
  outputs = inputs: inputs.yen.lib.mkFlake {
    inherit inputs;
    inherit (inputs.nixpkgs) lib;
  } (inputs.import-tree ./modules);
}
```

```nix
# 1.0.0
{
  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    yen.url = "github:vic/yen";
    yen-std.url = "github:vic/yen?dir=std"; # optional
  };
  outputs = inputs: inputs.yen.mkFlake {
    inherit inputs;
    inherit (inputs.nixpkgs) lib;
  } ./modules;
}
```

### 2. Root kind (`yen.kinds.fleet` → `yen.kinds.root`)

Remove manual `yen.kinds.fleet` and `yen.fleet.main = { };` declarations.
`1.0.0` provides a built-in singleton root scope (`yen.root` / `yen.kinds.root`) with built-in `out` and `errors` sinks.

```nix
# 0.1.0 (pvu)
yen.kinds.fleet.spawns.host = _: yen.host;
yen.fleet.main = { };
yen.sinks.mySink.reduce = yen.lib.reduce.merge;
```

```nix
# 1.0.0
yen.kinds.root.spawns.host = _: yen.host;
yen.kinds.root.sinks.mySink.reduce = reduce.merge;
```

### 3. Module arguments & top-level helpers

In `1.0.0`, every module receives `at`, `types`, `reduce`, `cycle`, `datalog`, and `graphs` directly as module arguments instead of digging through `yen.lib.*`.

| `0.1.0` (`pvu`) | `1.0.0` (`HEAD`) |
| --- | --- |
| `yen.lib.str`, `opt`, `maybe`, `derive`, `listOf`, `attrsOf`, `secret` | `types.str`, `types.opt`, `types.maybe`, `types.derive`, `types.listOf`, `types.attrsOf`, `types.secret` |
| `yen.lib.reduce.{list,set,one,maybe,last,merge,elements}` | `reduce.{list,set,flat,one,maybe,last,merge,keyed,layers,elements,modules}` |
| `yen.lib.all [ ... ]` | `at.all [ ... ]` |
| `[ a b ]` (selector list disjunction) | `at.anyOf [ a b ]` |
| `yen.lib.not s` | `at.not s` |
| `yen.lib.within s` | `at.under s` (or `at.parent s` / `at.nearest K s`) |
| `yen.lib.below K` | `at.under K` / `at.has K` |
| `yen.lib.pointing "on" yen.guest` (string field) | `yen.lib.pointing yen.kinds.guest.fields.on yen.guest` (`FieldRef`) |
| `yen.lib.graphs.*` / `yen.lib.datalog.*` | `graphs.*` / `datalog.*` (also on `yen.lib.{graphs,datalog}`) |
| `a == b` or string comparison on refs | `yen.lib.same a b` |

### 4. Replace `enum` and string tags with data-only kinds

`yen.lib.enum` is removed. Declare a data-only kind (a kind with no `spawns` entry) and match it with schema-checked `.where` selectors instead of lambda predicates.

```nix
# 0.1.0 (pvu)
yen.kinds.host.fields.cpu = yen.lib.maybe (yen.lib.enum [ "amd" "intel" ]);
yen.host.frodo.cpu = "amd";
yen.aspects.amd-kvm.at = s: s.cpu == "amd";
```

```nix
# 1.0.0
yen.kinds.cpu = { };
yen.cpu.amd = { };
yen.cpu.intel = { };
yen.kinds.host.fields.cpu = types.maybe yen.kinds.cpu;
yen.host.frodo.cpu = yen.cpu.amd;
yen.aspects.amd-kvm.at = yen.kinds.host.where { cpu = yen.cpu.amd; };
```

### 5. Use `extends`, `wall = true`, and `into`/`intoParent`

Replace manual field copying across `host`/`guest`/`mac`/`home` with `extends`, replace manual standalone-home sink walls with `wall = true` + `passUp`, and forward sinks declaratively with `into` / `intoParent`.

```nix
# 1.0.0
yen.kinds.machine = {
  extends = yen.kinds.place;
  sinks.os = {
    reduce = reduce.modules;
    allowOrphan = true;
  };
};

yen.kinds.host = {
  extends = yen.kinds.machine;
  sinks.nixos = {
    reduce = reduce.modules;
    into.out = { host, nixos, ... }: {
      nixosConfigurations.${host.name} = inputs.nixpkgs.lib.nixosSystem {
        system = host.system.name;
        modules = nixos;
      };
    };
  };
};

yen.kinds.home = {
  extends = yen.kinds.place;
  wall = true;
  passUp = [ yen.kinds.root.sinks.out ];
};
```

### 6. Batteries, Kits, Agent tools, and Lean verifier moved to sub-flakes

| `0.1.0` (`pvu`) | `1.0.0` (`HEAD`) |
| --- | --- |
| `yen.lib.batteries.*` | `github:vic/yen?dir=std` → `std.modules.{machines,resources,all}` & `std.lib.*` |
| `yen.lib.kits.*` | `github:vic/yen?dir=std` → `std.kits.{sshd,borg,postgres,wireguard,monitoring,remote-builders,disko,facter,homelab}` |
| `yen.lib.{stage,grant,narrow,program,without}` | `github:vic/yen?dir=agent` → `agent.{stage,grants,floor,program,without}` |
| `lean/` + `yen.lib.batteries.lean.verify` | `github:vic/yen?dir=lean` → `nix run github:vic/yen?dir=lean -- verdict.json` & `yen-lean.lib.{verify,waves,verifyWaves,verifyChange}` on `.#yen.check.lean` |
| `yen.lib.rdf`, `yen.lib.uKanren`, `asOf`/`history`, `mcp/` | Removed from core; queries run via `.#yen.ask.<name>` and pure-Nix proofs via `datalog.verifyCertificate` |

### 7. Stored queries & CLI commands (`query.nix` → `.#yen`)

In `0.1.0`, `result.ask` took a string query name (`r.ask "freePort" { ... }`), and inspecting a flake required a separate `query.nix` with `--impure`.
In `1.0.0`, `ask` is an attribute set (`result.ask.freePort { ... }`) exposed directly on every `mkFlake` flake at `.#yen`:

```sh
# 0.1.0 (pvu)
nix eval --impure --file query.nix errors
nix eval --impure --file query.nix check.ok
nix eval --impure --file query.nix graph.scopes
nix eval --impure --expr '(import ./query.nix).ask "freePort" { name = "frodo"; }'

# 1.0.0 (pure flake eval — no query.nix, no --impure)
nix eval .#yen.ok
nix eval --json .#yen.errors
nix eval --json .#yen.check.violations
nix eval --json .#yen.scopes --apply 'map (s: s.id)'
nix eval --json .#yen.explain --apply 'f: f "postgres" "host:db"'
nix eval --json .#yen.impact --apply 'f: f "host:db"'
nix eval --json .#yen.ask.freePort --apply 'f: f { place = "frodo"; }'

# Export and verify a portable Lean 4 proof certificate across fleets:
nix eval --json .#yen.check.lean > verdict.json
nix run github:vic/yen?dir=lean -- verdict.json

# When a check or invariant fails closed:
nix eval --json .#invalid-flake-errors
```

### 8. Aspect composition & deduplication

- Use `reduce.modules` for NixOS, nix-darwin, and Home Manager module sinks so diamond imports deduplicate deterministically by module `key`.
- Use `use = [ yen.aspects.a ]`, `drop = [ yen.aspects.b ]`, `drop.subtree = [ ... ]`, and `on.<kind>` instead of hand-wired aspect inclusion.
- Replace ad-hoc `mkDefault`/`mkForce` layering inside Yen with aspect `settings` (ranked by specificity) or `reduce.layers`.
- For non-flake projects, `default.nix` continues to work with `(import ./yen).eval ./modules` and `nix-instantiate --eval --strict --json -A ok`.

---

## Real-world reference migration

See [`vic/vix`](https://github.com/vic/vix) for a 155-module fleet migrated from `0.1.0` to `1.0.0`.
It covers NixOS, nix-darwin, Home Manager, devShells, and Neovim using `extends`, ref enums, `wall = true`, native `yen.kits`, Datalog invariants, and `.#yen.ask.*` queries.
