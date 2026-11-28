{
  description = "Yen Lean 4 certificate verifier (`yen-cert-check`): machine-checked Datalog soundness, fact shape, and deploy waves";

  inputs = {
    nixpkgs.url = "https://nixos.org/channels/nixos-unstable/nixexprs.tar.xz";
  };

  outputs =
    inputs:
    let
      b = builtins;
      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "x86_64-darwin"
        "aarch64-darwin"
      ];
      forSystems =
        f:
        b.listToAttrs (
          map (sys: {
            name = sys;
            value = f sys inputs.nixpkgs.legacyPackages.${sys};
          }) systems
        );

      hasRoot = b.pathExists (inputs.self.sourceInfo + "/default.nix");
      yen = if hasRoot then import inputs.self.sourceInfo else null;

      buildChecker = pkgs: pkgs.callPackage ./package.nix { };

      # Convert a Yen adjacency map `{ a = [ "b" ]; b = []; }` into `{ edges; layers; }` for `--waves`
      wavesPayload = graph: {
        edges = b.concatLists (
          map (
            u:
            map (v: [
              u
              v
            ]) graph.${u}
          ) (b.attrNames graph)
        );
        layers = if yen != null then yen.lib.graphs.waves graph else [ ];
      };

      # Derivation helper: fails unless Lean verifies `result.check.lean` AND `result.errors == []`
      verify =
        {
          pkgs,
          result,
          checker ? buildChecker pkgs,
        }:
        pkgs.runCommand "yen-lean-verdict"
          {
            nativeBuildInputs = [ checker ];
            verdict = b.toJSON result.check.lean;
            passAsFile = [ "verdict" ];
            errors = toString (b.length (result.errors or [ ]));
          }
          ''
            yen-cert-check "$verdictPath" > "$out"
            if [ "$errors" != 0 ]; then
              echo "the fleet has $errors errors: nix eval --json .#invalid-flake-errors" >&2
              exit 1
            fi
          '';

      # Derivation helper: fails unless Lean verifies deploy waves are acyclic and respect every edge
      verifyWaves =
        {
          pkgs,
          waves,
          checker ? buildChecker pkgs,
        }:
        pkgs.runCommand "yen-lean-waves"
          {
            nativeBuildInputs = [ checker ];
            payload = b.toJSON waves;
            passAsFile = [ "payload" ];
          }
          ''
            yen-cert-check --waves "$payloadPath" > "$out"
          '';

      # Derivation helper: verifies staged verdict and prints the relevance cone
      verifyChange =
        {
          pkgs,
          staged,
          checker ? buildChecker pkgs,
        }:
        pkgs.runCommand "yen-lean-change"
          {
            nativeBuildInputs = [ checker ];
            payload = b.toJSON (staged.lean or staged);
            passAsFile = [ "payload" ];
          }
          ''
            yen-cert-check --change "$payloadPath" > "$out"
          '';

      # End-to-end integration test against real Yen 1.0.0 fleets (clean, violating, mutant, aggregate, waves, change)
      e2eBaseMod =
        {
          yen,
          types,
          ...
        }:
        {
          yen.kinds.env = { };
          yen.env.prod = { };
          yen.env.staging = { };
          yen.kinds.machine.fields.env = types.opt yen.kinds.env yen.env.prod;
          yen.kinds.host = {
            extends = yen.kinds.machine;
            fields = {
              db = types.maybe yen.kinds.host;
              replicas = types.opt types.int 3;
            };
          };
          yen.kinds.root.spawns.host = _: yen.host;
          yen.host.pg.env = yen.env.prod;
          yen.host.web = {
            env = yen.env.prod;
            db = yen.host.pg;
            replicas = 3;
          };
          yen.aspects.hardened.at = yen.kinds.host;
          yen.invariants = {
            db-same-env =
              {
                H,
                D,
                E1,
                E2,
              }:
              {
                bad = H;
                pos = [
                  (yen.facts.host.db H D)
                  (yen.facts.host.env H E1)
                  (yen.facts.host.env D E2)
                ];
                when = [ (E1.neq E2) ];
              };
            prod-ha =
              { H, R }:
              {
                bad = H;
                pos = [
                  (yen.facts.host.env H yen.env.prod)
                  (yen.facts.host.replicas H R)
                ];
                when = [ (R.lt 2) ];
              };
            all-hardened =
              { H }:
              {
                bad = H;
                pos = [ (yen.facts.kind yen.kinds.host H) ];
                neg = [ (yen.facts.has yen.aspects.hardened H) ];
              };
          };
        };

      e2eCheck =
        pkgs: checker:
        (
          cleanRes: badRes: stagedGood: aggRes:
          pkgs.runCommand "yen-lean-e2e"
            {
              nativeBuildInputs = [ checker ];
              cleanJson = b.toJSON cleanRes.check.lean;
              badJson = b.toJSON badRes.check.lean;
              mutantJson = b.toJSON (
                cleanRes.check.lean
                // {
                  certificate = {
                    proved = [ ];
                    refuted = map (e: e // { stage = 0; }) cleanRes.check.lean.certificate.refuted;
                  };
                }
              );
              aggJson = b.toJSON aggRes.check.lean;
              wavesJson = b.toJSON (wavesPayload {
                app = [ "db" ];
                edge = [ "app" ];
                db = [ ];
              });
              cyclicWavesJson = b.toJSON {
                edges = [
                  [
                    "a"
                    "b"
                  ]
                  [
                    "b"
                    "a"
                  ]
                ];
                layers = [
                  [ "a" ]
                  [ "b" ]
                ];
              };
              changeJson = b.toJSON {
                base = cleanRes.check.lean;
                staged = stagedGood.check.lean;
              };
              passAsFile = [
                "cleanJson"
                "badJson"
                "mutantJson"
                "aggJson"
                "wavesJson"
                "cyclicWavesJson"
                "changeJson"
              ];
            }
            ''
              set -eu
              echo "=== 1. Clean 1.0.0 fleet (extends + neq + lt + neg) ==="
              yen-cert-check "$cleanJsonPath"

              echo "=== 2. Violating 1.0.0 fleet must exit 1 ==="
              set +e
              yen-cert-check "$badJsonPath"
              rc=$?
              set -e
              test "$rc" -eq 1

              echo "=== 3. Tampered certificate mutant must exit 1 ==="
              set +e
              yen-cert-check "$mutantJsonPath"
              rc=$?
              set -e
              test "$rc" -eq 1

              echo "=== 4. Aggregate rule must fail closed with exit 2 ==="
              set +e
              yen-cert-check "$aggJsonPath"
              rc=$?
              set -e
              test "$rc" -eq 2

              echo "=== 5. Acyclic deploy waves must exit 0; cyclic waves must exit 1 ==="
              yen-cert-check --waves "$wavesJsonPath"
              set +e
              yen-cert-check --waves "$cyclicWavesJsonPath"
              rc=$?
              set -e
              test "$rc" -eq 1

              echo "=== 6. Staged change relevance cone must exit 0 ==="
              yen-cert-check --change "$changeJsonPath"

              touch "$out"
            ''
        )
          (yen.eval e2eBaseMod)
          (yen.eval [
            e2eBaseMod
            (
              { yen, ... }:
              {
                yen.host.staging-api = {
                  env = yen.env.staging;
                  db = yen.host.pg;
                };
              }
            )
          ])
          (yen.eval [
            e2eBaseMod
            (
              { yen, ... }:
              {
                yen.host.worker = {
                  env = yen.env.prod;
                  replicas = 2;
                };
              }
            )
          ])
          (
            yen.eval (
              { yen, ... }:
              {
                yen.kinds.root.spawns.host = _: yen.host;
                yen.kinds.host = { };
                yen.host.a = { };
                yen.invariants.too-few =
                  {
                    R,
                    N,
                    H,
                  }:
                  {
                    bad = N;
                    pos = [ (yen.facts.kind yen.kinds.root R) ];
                    aggs = [
                      (yen.facts.count {
                        out = N;
                        pos = [ (yen.facts.kind yen.kinds.host H) ];
                      })
                    ];
                    when = [ (N.lt 2) ];
                  };
              }
            )
          );
    in
    {
      packages = forSystems (
        _: pkgs:
        (pkg: {
          yen-cert-check = pkg;
          default = pkg;
        })
          (buildChecker pkgs)
      );

      apps = forSystems (
        _: pkgs:
        (
          pkg:
          (app: {
            yen-cert-check = app;
            default = app;
          })
            {
              type = "app";
              program = "${pkg}/bin/yen-cert-check";
              inherit (pkg) meta;
            }
        )
          (buildChecker pkgs)
      );

      checks = forSystems (
        _: pkgs:
        (
          checker:
          {
            yen-cert-check = checker;
          }
          // (if hasRoot then { verify-fleet-e2e = e2eCheck pkgs checker; } else { })
        )
          (buildChecker pkgs)
      );

      lib = {
        inherit
          verify
          verifyWaves
          verifyChange
          ;
        waves = wavesPayload;
      };
    };
}
