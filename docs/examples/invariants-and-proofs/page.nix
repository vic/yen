# Verification: Whole-fleet invariants, fail-closed builds, why/whyNot debugging, and Lean 4 certificates.
{
  yen,
  yenPkg,
  std,

  ...
}:
let
  b = builtins;
  d = yen.helpers.docs;
  goodFleet = yenPkg.eval {
    args = {
      inherit std;
    };
    modules = [
      ./_files/schema.nix
      ./_files/good.nix
    ];
  };
  badFleet = yenPkg.eval {
    args = {
      inherit std;
    };
    modules = [
      ./_files/schema.nix
      ./_files/_bad.nix
      ./_files/_debug.nix
    ];
  };

  whyBad = badFleet.ask.whyBad { };
  serves = badFleet.ask.serves { };
  violatedNames = map (v: v.invariant) badFleet.check.violations;
in
{
  yen.page.invariants-and-proofs = {
    title = "Whole-Fleet Rules & Lean 4 Proofs";
    section = yen.section.datalog;
    target = "docs/invariants-and-proofs.md";
    order = 10;
    summary = "Block duplicate IPs, staging-to-prod leaks, and policy violations across every host before `nixos-rebuild` runs, with optional Lean 4 verification.";
    checks = {
      good-fleet-ok = goodFleet.ok && goodFleet.check.violations == [ ];
      bad-fleet-refused =
        !badFleet.ok
        && badFleet.out ? invalid-flake-errors
        && b.elem "no-debug-in-prod" violatedNames
        && b.elem "unique-ip" violatedNames
        && b.any (
          v: (v.message or null) == "debug-port must never run on production hosts"
        ) badFleet.check.violations;
      check-questions-by-ref =
        whyBad.why != [ ]
        && whyBad.whyNot != [ ]
        &&
          whyBad.proof.atom == [
            "bad"
            "unique-ip"
            "host:worker"
          ]
        && whyBad.judge == "supported";
      datalog-by-ref =
        serves.servesApi
        && !serves.servesWorker
        && serves.why != [ ]
        && serves.whyNot != [ ]
        && serves.proof != null
        && serves.judge == "supported"
        && serves.certified;
      string-relation-refused = serves.refused == [ "not-a-literal" ];
      good-lean-cert-export =
        b.length goodFleet.check.lean.rules == 3
        && b.length goodFleet.check.lean.facts > 0
        && goodFleet.check.lean.certificate.proved == [ ];
      bad-lean-cert-proves-bad = b.any (
        e: b.head e.atom == "\"bad\""
      ) badFleet.check.lean.certificate.proved;
    };
    body = ''
      While per-host `assertions` verify each machine individually, `yen.invariants.<name>` checks rules across your **entire fleet** together in one pure-Nix ${d.tupu}-inspired Datalog solver.
      If any rule triggers — such as two hosts sharing an IP address or debug mode enabled in production — `yen.mkFlake` holds back deployable outputs and points straight at the offending machines.

      ## 1. Write two whole-fleet rules

      Each rule names the variables it matches (`H`, `A`, `B`, `IP`), binds `bad` to the offending host, optionally sets a human-readable `message`, and lists the facts (`pos`) and conditions (`when`) that represent a mistake.
      Rules can live globally under `yen.invariants.<name>` or **inline** right on an aspect (`yen.aspects.<name>.invariant`) using `yen.facts.has <aspectRef> H`.

      ${d.file ./_files/schema.nix "modules/rules.nix"}

      With a clean fleet (`modules/hosts.nix`), `nix eval .#yen.ok` returns `true` and every host builds normally:

      ${d.file ./_files/good.nix "modules/hosts.nix"}

      ${d.sh ''
        nix eval .#yen.ok
        nix eval --json .#yen.check.violations
      ''}

      ## 2. Watch Yen block a broken fleet

      Now suppose someone enables `debug = true` on `api` in production and gives `worker` the same IP address:

      ${d.file ./_files/_bad.nix "modules/_bad.nix"}

      Yen catches **both** violations before `nixos-rebuild` or `kubectl` ever runs:

      ${d.output "nix eval --json .#yen.check.violations" {
        inherit (badFleet) ok;
        violations = map (v: {
          inherit (v) invariant at;
        }) badFleet.check.violations;
      }}

      ## 3. Debugging why a rule did (or did not) fire

      Every question names its row by reference, never by a string.
      `result.check.bad.<invariant> host` is the violation row of an invariant, and `yen.relations.<r> term…` is a relation row:
      - `result.check.why` and `result.check.proof` show the chain of facts that proved a violation.
      - `result.check.whyNot` explains why a row was *not* derived.
      - `result.check.judge` compares two rows: `supported`, `refuted`, `both`, `unknown`, or `neither`.

      `yen.datalog` asks the same questions of a program solved outside the fleet, and `yen.datalog.verifyCertificate` re-checks its certificate in pure Nix.
      A stored query (`yen.queries`) has the refs, so it is the place to ask:

      ${d.file ./_files/_debug.nix "modules/debug.nix"}

      `api` serves and `worker` does not, because `drained` holds for `worker`.
      The hand-written list `[ "web" "api" ]` is refused with `not-a-literal`:

      ${d.output "nix eval --json .#yen.ask.serves --apply 'f: f {}'" {
        inherit (serves)
          servesApi
          servesWorker
          judge
          certified
          refused
          ;
      }}

      ## Independent Lean 4 Verification

      Sometimes the machine deploying your fleet — or a security reviewer auditing a change — should not have to run Nix on your whole repository or trust Yen's pure-Nix solver.

      Every evaluated fleet exposes a lazy JSON certificate at `.#yen.check.lean`.
      Source CI exports that small JSON file and ships it to the deploy host:

      ${d.sh ''
        # 1. Source fleet CI exports the verdict certificate
        nix eval --json .#yen.check.lean > verdict.json

        # 2. Deploy target or auditor checks it with the standalone Lean 4 binary
        nix run github:vic/yen?dir=lean -- verdict.json
      ''}

      The `lean/` sub-flake is completely opt-in (zero Mathlib, zero `sorry`).
      It independently re-checks every rule and fact from `verdict.json` and exits non-zero if any violation is true or undefined.
      Pass `--waves` to print parallel deploy waves from the certificate, or `--change host:api` to see which hosts are affected by a change.

      Next, derive multi-hop SSH routes and counts automatically in [Derived Topology & Multi-Hop Rules](/datalog/relations-and-rules/).
    '';
  };
}
