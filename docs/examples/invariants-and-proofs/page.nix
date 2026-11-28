# Datalog: Fleet-wide invariants (`yen.invariants`), fail-closed `out`/`flake`, proofs (`why`/`whyNot`), and certificates.
{
  yen,
  yenPkg,
  datalog,
  ...
}:
let
  b = builtins;
  d = yen.helpers.docs;
  goodFleet = yenPkg.eval ./_files;
  badFleet = yenPkg.eval [
    ./_files/schema.nix
    ./_files/_bad.nix
  ];

  # Standalone proof & certificate verification check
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
in
{
  yen.page.invariants-and-proofs = {
    title = "Invariants, Proofs & Certificates";
    section = yen.section.datalog;
    target = "docs/invariants-and-proofs.md";
    order = 20;
    summary = "Enforce fail-closed fleet policies with `yen.invariants` and verify derivations using `why`, `whyNot`, and `verifyCertificate`.";
    checks = {
      good-fleet-ok = goodFleet.ok && goodFleet.check.violations == [ ];
      bad-fleet-refused =
        !badFleet.ok
        && badFleet.out ? invalid-flake-errors
        && b.length badFleet.check.violations == 1
        && (b.head badFleet.check.violations).invariant == "no-debug-in-prod";
      cert-verified = certOk;
      why-not-found-drained = whyNotWeb2 != [ ];
      good-lean-cert-export =
        b.length goodFleet.check.lean.rules == 1
        && b.length goodFleet.check.lean.facts == 49
        && goodFleet.check.lean.certificate.proved == [ ];
      bad-lean-cert-proves-bad = b.any (
        e: b.head e.atom == "\"bad\""
      ) badFleet.check.lean.certificate.proved;
    };
    body = ''
      Write fleet-wide policies under `yen.invariants.<name>`.
      Each invariant is a pure-Nix Datalog rule binding `bad` to any violating scope or node.

      ${d.file ./_files/schema.nix "modules/schema.nix"}

      Verify your fleet from the terminal or CI before running `nixos-rebuild` or `kubectl`:

      ${d.sh ''
        nix eval .#yen.ok
        nix eval --json .#yen.check.violations
      ''}

      With a clean inventory (`good.nix`), `.#yen.ok` returns `true` and `.#yen.check.violations` returns `[]`.
      Now introduce a host that breaks the policy (`_bad.nix`):

      ${d.file ./_files/_bad.nix "variants/bad.nix"}

      Yen fails closed.
      Running `sudo nixos-rebuild switch --flake .#web` cannot build because deployable outputs are removed.
      Inspect the refusal with `nix eval --json .#invalid-flake-errors` (or `.#yen.check.violations`):

      ${d.sh ''
        nix eval .#yen.ok
        nix eval --json .#invalid-flake-errors
      ''}

      ${d.output "nix eval --json .#yen.check.violations" {
        inherit (badFleet) ok;
        inherit (badFleet.check) violations;
      }}

      ## Zero cost when unused

      If a fleet declares no `yen.invariants`, Yen skips invariant checking completely with zero overhead.

      ## Proof exploration and certificates

      The ${d.tupu}-inspired solver also exposes standalone verification tools under `yen.datalog`:

      - **`why` / `proof`** show why a fact was derived.
      - **`whyNot`** explains why a fact was blocked (for example, `serves("web-2")` blocked because `drained("web-2")` holds).
      - **`judge`** compares competing positive and negative atoms (`pos`, `neg`, `both`, `neither`).
      - **`verifyCertificate solved.rules solved.certificate`** independently verifies the WFS/stratified certificate in pure Nix (`${
        if certOk then "true" else "false"
      }` above).

      ## Independent Lean 4 verification

      Every fleet lazily exports a portable JSON proof certificate at `.#yen.check.lean`.
      You can verify that certificate outside Nix using the opt-in Lean 4 checker at `github:vic/yen?dir=lean`.
      Core, `std/`, and `agent/` stay at zero external inputs because the Lean verifier lives in its own sub-flake.

      Export the certificate on CI or a source fleet, transfer the JSON file, and verify it before deploying:

      ${d.sh ''
        # Source fleet CI exports the verdict certificate
        nix eval --json .#yen.check.lean > verdict.json
        scp verdict.json deploy@target:/var/lib/deploy/

        # Target runner verifies it in Lean 4 without evaluating the source flake
        nix run github:vic/yen?dir=lean -- /var/lib/deploy/verdict.json
      ''}

      Lean checks fact shape (`shape_no_cycle`), grounds the rules independently, and verifies every violation is refuted (`verify_sound` and `verify_wfm`).
      The Lean codebase uses zero Mathlib and zero `sorry` axioms.

      ```console
      # Clean fleet (exit 0)
      verified: no violation is true or undefined (1 rules, 49 facts, 49 ground rules, 0 proved, 0 refuted)

      # Violating fleet (exit 1)
      rejected: violations not refuted (1 rules, 36 facts, 37 ground rules, 3 proved, 0 refuted):
        ["bad", "no-debug-in-prod", "host:api"]
      ```

      You can also check deploy waves (`--waves`), check staged change relevance cones (`--change`), or wire a check into `nix flake check`:

      ```nix
      # Add `yen-lean.url = "github:vic/yen?dir=lean";` to flake inputs
      checks.x86_64-linux.lean = inputs.yen-lean.lib.verify {
        inherit pkgs;
        result = self.yen;
      };
      ```

      Next, query your fleet and compute deploy waves in [Queries, Stored Queries & Graphs](/datalog/queries-and-graphs/).
    '';
  };
}
