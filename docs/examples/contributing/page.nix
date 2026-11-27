# Generates root `CONTRIBUTING.md` directly from the docs Yen fleet.
{
  yen,
  ...
}:
{
  yen.page.contributing = {
    title = "Contributing to Yen";
    section = yen.section.project;
    target = "CONTRIBUTING.md";
    order = 2;
    summary = "Coding standards, design invariants, and verification workflow for Yen.";
    checks = {
      has-rules = true;
    };
    body = ''
      # Contributing to Yen

      This file is generated from `docs/examples/contributing/page.nix`. Edit that file, not `CONTRIBUTING.md`.

      ## Core design principles

      1. **Refs, never strings.** Every tag, enum, kind, field, sink, aspect, kit, role, and relation is a first-class Nix reference. Define data-only kinds (`yen.kinds.gpu = {}; yen.gpu.nvidia = {};`) instead of string enums.
      2. **Zero external dependencies in core, `std`, and `agent`.** Pure Nix builtins only.
      3. **One engine for `at` and Datalog.** Every `at` selector compiles to Datalog rules evaluated by the same stratified semi-naive solver that runs `yen.relations` and `yen.invariants`.
      4. **One reactive pipeline for sinks and Cycle.js.** Declarative emissions, `cycle = sources: sinks`, kind walls, and aspect middleware all flow through the same `sources -> sinks` fixpoint.
      5. **Fail closed.** Return structured error records (`yen.errWith`) instead of crashing with `throw`/`abort`/`assert`.

      ## Nix coding standards (mechanically enforced by `tests/style.nix`)

      Every `.nix` file under `lib/`, `tests/`, `std/`, `agent/`, `docs/`, and `templates/` MUST obey:

      - **At most one `let` per file, at the top.** Never nest `let ... in` inside expressions; decompose with top-level helper functions in the single `let` block.
      - **Bind `b = builtins;`** and qualify every builtin (`b.mapAttrs`, `b.foldl'`, `b.elem`, etc.).
      - **Zero `rec`**, **zero `with`**, **zero `throw`**, **zero `abort`**, **zero `assert`**.
      - **Zero `import`** inside `lib/`, `std/modules/`, `std/kits/`, `agent/lib/`, and `docs/examples/`. The root loader (`default.nix`) injects `self._meta.importFile` where module loading requires it.
      - **Every public export in `lib/api.nix`** MUST carry a `#:` documentation comment directly above it.
      - **Every engine error code** MUST be documented in `docs/examples/errors-reference/page.nix`.
      - **Format with `nixfmt`** and ensure **`statix check -c statix.toml .`** reports zero warnings (never silence warnings with `deadnix: skip`).

      ## Kits & assemblies rules

      - Kits declare `settings`, `roles`, optional `exports`, and optional `parts` (composing sub-kits cleanly).
      - A kit sets no fleet-global names, evaluates no external flake, reads no host filesystem paths, and leaks nothing between separate assemblies (`peers.<role>` is strictly isolated per assembly).
      - Every role binding uses typed refs (`yen.host.nas`, `yen.kits.sshd.roles.server`), never strings.

      ## Verification & armed mutants

      1. Write the test or doc example first and observe it fail.
      2. Implement the minimal fix and observe it pass.
      3. For every new check or invariant, **arm a mutant**: intentionally break the invariant, observe the check fail, restore the fix, and observe the check pass again.
      4. Run all local verification commands before committing:

      ```sh
      statix check -c statix.toml .
      nixfmt --check .
      nix-instantiate --eval --strict --json ./tests/_run.nix -A summary
      nix eval --json ".?dir=std#tests.summary"
      nix eval --json ".?dir=agent#tests.summary"
      nix-instantiate --eval --strict --json ./docs/default.nix -A tests.summary
      nix eval --json ".?dir=docs#tests.summary"
      ```

      5. Regenerate `README.md` and `CONTRIBUTING.md` whenever `docs/examples/{readme,contributing}/page.nix` changes:

      ```sh
      nix run ".?dir=docs#write-docs"
      ```

      ## Pull requests

      - One logical change per pull request.
      - Add review fixes as commits on top; do not force-push.
      - Report exact verification commands run and their outputs.
    '';
  };
}
