# Verification: Whole-fleet invariants, fail-closed builds, why/whyNot debugging, and Lean 4 certificates.
{
  yen,
  yenPkg,
  std,
  datalog,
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
    ];
  };

  # Standalone derivation-debugging check (`whyNot` + `verifyCertificate`).
  rules = [
    {
      head = [
        "serves"
        "?X"
      ];
      pos = [
        [
          "web"
          "?X"
        ]
      ];
      neg = [
        [
          "drained"
          "?X"
        ]
      ];
    }
  ];
  facts = [
    [
      "web"
      "web-1"
    ]
    [
      "web"
      "web-2"
    ]
    [
      "drained"
      "web-2"
    ]
  ];
  solved = datalog.solveProgram { } rules facts;
  certOk = datalog.verifyCertificate solved.rules solved.certificate;
  whyNotWeb2 = datalog.whyNot solved.rules solved.model [
    "serves"
    "web-2"
  ];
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
        && b.elem "unique-ip" violatedNames;
      cert-verified = certOk;
      why-not-found-drained = whyNotWeb2 != [ ];
      good-lean-cert-export =
        b.length goodFleet.check.lean.rules == 2
        && b.length goodFleet.check.lean.facts > 0
        && goodFleet.check.lean.certificate.proved == [ ];
      bad-lean-cert-proves-bad = b.any (
        e: b.head e.atom == "\"bad\""
      ) badFleet.check.lean.certificate.proved;
    };
    body = ''
      NixOS `assertions` only see one machine at a time.
      They cannot tell you that two servers share the same IP address, or that a staging app points at a production database.

      In Yen, `yen.invariants.<name>` checks rules across your **entire fleet** in one pass using a pure-Nix ${d.tupu}-inspired Datalog solver.
      If any rule triggers, `yen.mkFlake` refuses to export `nixosConfigurations` and points straight at the offending machines.

      ## 1. Write two whole-fleet rules

      Each rule names the variables it matches (`H`, `A`, `B`, `IP`), binds `bad` to the offending host, and lists the facts (`pos`) and conditions (`when`) that represent a mistake.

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

      When a complex rule surprises you, Yen's Datalog module can explain both positive and negative derivations:
      - `datalog.why` and `datalog.proof` show the exact chain of facts that proved a violation.
      - `datalog.whyNot` explains why a fact was *not* derived (for example, `web-2` was skipped because `drained("web-2")` holds).
      - `datalog.verifyCertificate` re-checks a derivation certificate independently in pure Nix.

      ${d.output "datalog.whyNot + verifyCertificate" {
        certificateValid = certOk;
        whyNotServesWeb2 = whyNotWeb2;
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
