# Agents

Read this file and [CONTRIBUTING.md](CONTRIBUTING.md) before editing any code in this repository.

## Read first

1. [CONTRIBUTING.md](CONTRIBUTING.md): coding standards, ref-only design rules, kit/assembly rules, and verification commands. Generated from `docs/examples/contributing/page.nix` — edit that file, not `CONTRIBUTING.md`.
2. `lib/api.nix`: the complete public API surface (`#:` doc comments are mechanically verified by `docs/examples/api-reference/page.nix`).
3. Two or more existing examples in `docs/examples/*/page.nix` and `std/kits/*.nix` closest to your change.

## Core invariants never to break

- **Refs, never strings**: never use string tags or string enums. Use data-only kinds (`yen.kinds.gpu = {}; yen.gpu.nvidia = {};`) and first-class refs (`KindRef`, `FieldRef`, `SinkRef`, `AspectRef`, `KitRef`, `RoleRef`, `RelRef`).
- **One `let` per file, at the top**: no nested `let`, no `rec`, no `with`, no `throw`, no `abort`, no `assert`, and no `import` inside `lib/`, `std/modules/`, `std/kits/`, `agent/lib/`, or `docs/examples/`. Bind `b = builtins;` and qualify every builtin.
- **Zero external inputs** in root `flake.nix`, `std/flake.nix`, and `agent/flake.nix`.
- **Unified engines**: every `at` selector compiles to Datalog (`lib/_core/select_compile.nix`); every aspect, `cycle`, and kit role runs through the unified lazy per-sink Cycle.js fixpoint (`lib/_engine/5-route.nix`).
- **Fail closed**: return structured error records (`yen.errWith` with a documented `code` in `docs/examples/errors-reference/page.nix`).
- **Arm every new check with a mutant**: intentionally break the invariant, observe the check fail, restore the fix, and observe it pass.

## Workflow

1. Write the test or `docs/examples/<slug>/page.nix` check first and observe it fail.
2. Implement the fix at the root invariant (never a workaround) and observe it pass.
3. Run `nixfmt .` and `statix check -c statix.toml .`.
4. Regenerate `README.md` and `CONTRIBUTING.md` with `nix run ".?dir=docs#write-docs"` whenever their `page.nix` changed.
5. Run all four suites before claiming done:
   - `nix-instantiate --eval --strict --json ./tests/_run.nix -A summary`
   - `nix eval --json ".?dir=std#tests.summary"`
   - `nix eval --json ".?dir=agent#tests.summary"`
   - `nix eval --json ".?dir=docs#tests.summary"`

State plainly what you ran and what you did not run. Do not force-push pull requests.

