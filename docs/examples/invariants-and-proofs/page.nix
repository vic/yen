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
    };
    body = ''
      Write fleet-wide policies under `yen.invariants.<name>`.
      Each invariant is a pure-Nix Datalog rule binding `bad` to any violating scope or node.

      ${d.file ./_files/schema.nix "modules/schema.nix"}

      With a clean inventory (`good.nix`), `result.ok` is `true` and `result.check.violations` is empty.
      When a host breaks the policy (`_bad.nix`):

      ${d.file ./_files/_bad.nix "variants/bad.nix"}

      Yen fails closed.
      Both `result.out` and `result.flake` refuse to emit configurations and return `invalid-flake-errors` instead:

      ${d.value {
        inherit (badFleet) ok;
        inherit (badFleet.check) violations;
      }}

      ## Zero cost when unused

      If a fleet declares no `yen.invariants`, Stage 6 skips invariant solving completely with zero overhead.

      ## Proof exploration and certificates

      The ${d.tupu}-inspired solver also exposes standalone verification tools under `yen.datalog`:

      - **`why` / `proof`** show why a fact was derived.
      - **`whyNot`** explains why a fact was blocked (for example, `serves("web-2")` blocked because `drained("web-2")` holds).
      - **`judge`** compares competing positive and negative atoms (`pos`, `neg`, `both`, `neither`).
      - **`verifyCertificate solved.rules solved.certificate`** independently verifies the WFS/stratified certificate in pure Nix (`${
        if certOk then "true" else "false"
      }` above).

      Next, query your fleet and compute deploy waves in [Queries, Stored Queries & Graphs](/datalog/queries-and-graphs/).
    '';
  };
}
