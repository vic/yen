# Entry point of the "Try it" drawer: what a browser guest evaluates.
#   page pageDir: one documentation page, without the docs fleet engine.
#     `checks`: the page module called with the arguments the docs fleet gives it.
#     `yen`: the page's example files (`_files`) as a Yen fleet.
#   template.eval: every starter template, evaluated as its flake does (`dir/modules`) but
#     without nixpkgs. ../default.nix checks every one.
#   repl.page / repl.template: the scope of the guest's `nix repl` (`yen`, `checks`, the `help`
#     tour, and small helpers). `:r` in the REPL evaluates it again, so edits show at once.
#   start: the REPL lines tmux types when the guest starts, per page and template.
#     ../flake.nix publishes them in pins.json.
{ root }:
let
  b = builtins;
  yenPkg = import root;
  std = import (root + "/std") yenPkg;
  agent = import (root + "/agent") yenPkg;
  docsModule = import (root + "/docs/modules/fleet.nix") {
    yen = { };
    inherit yenPkg std;
    rootDir = root;
  };
  inherit (docsModule.yen.helpers) docs;
  pageArgs = {
    yen = yenPkg // {
      helpers.docs = docs;
    };
    inherit yenPkg std agent;
    rootDir = root;
  };
  pageChecks =
    pageDir:
    (
      pageFn:
      b.foldl' (acc: p: acc // p.checks) { } (
        b.attrValues (pageFn (b.intersectAttrs (b.functionArgs pageFn) pageArgs)).yen.page
      )
    )
      (import (pageDir + "/page.nix"));
  pageFleet =
    files:
    yenPkg.eval {
      args = {
        inherit std agent;
        inputs.yen-std = std;
      };
      modules = [
        files
        docs.stdOut
      ];
    };
  # args: what the template's flake passes to mkFlake, minus nixpkgs.
  # nixpkgs: the template builds NixOS systems, so `out` and the values that read it
  # (`warnings`, `targets`, `declaredIn`, `reduced`) need flake inputs the guest does not have.
  templates = {
    noflake = {
      args = {
        inherit std;
      };
      nixpkgs = false;
    };
    kits-homelab = {
      args.inputs.yen-std = std;
      nixpkgs = false;
    };
    deploy-fleet = {
      args = {
        inherit std;
        inputs.yen-std = std;
      };
      nixpkgs = true;
    };
    non-nixos = {
      args.inputs = { };
      nixpkgs = false;
    };
    multi-platform = {
      args.inputs.yen-std = std;
      nixpkgs = false;
    };
    minimal = {
      args = {
        inherit std;
        inputs.yen-std = std;
      };
      nixpkgs = true;
    };
    fleet = {
      args = {
        inherit std;
        inputs.yen-std = std;
      };
      nixpkgs = true;
    };
  };
  templateEval =
    {
      name,
      dir ? root + "/templates/${name}",
    }:
    yenPkg.eval {
      inherit (templates.${name}) args;
      modules = dir + "/modules";
    };
  page =
    pageDir:
    (checks: {
      inherit checks;
      ok = b.all (v: v) (b.attrValues checks);
    })
      (pageChecks pageDir)
    // (if b.pathExists (pageDir + "/_files") then { yen = pageFleet (pageDir + "/_files"); } else { });

  lines = b.concatStringsSep "\n";
  str = b.toJSON;
  # Every (aspect, scope) pair of `yen.active`, outside `root`.
  pairsOf =
    yen:
    b.concatMap (
      a:
      map (s: {
        aspect = a;
        scope = s;
        on = yen.active.${a}.${s};
      }) (b.filter (s: s != "root") (b.attrNames yen.active.${a}))
    ) (b.attrNames yen.active);
  firstOr = fallback: xs: if xs == [ ] then fallback else b.head xs;
  placeholder = {
    aspect = "<aspect>";
    scope = "<scope>";
  };
  # The tour: `#` lines explain, every other line is one REPL command to type. Do not type the
  # `#` lines: the REPL reads one as the start of an expression. Examples use names from this fleet.
  tour =
    {
      yen,
      nixpkgs,
      checks,
    }:
    (
      pairs:
      (
        onPair: offPair: queries: kinds:
        lines (
          [
            "# ── Yen REPL tour ───────────────────────────────────────────────"
            "# `yen` holds the evaluation of the files on the left. Type the lines without `#` to run them."
            "# Type `yen.` and press Tab to list every value. A plain value prints one level deep;"
            "# `:p <value>` prints all of it."
            "#"
            "# 1. Did every type check, sink merge, and invariant pass?"
            "yen.ok"
            "# 2. When it did not: structured errors with a code, the file, and a fix."
            ":p yen.errors"
            "# 3. Every instance in the fleet (fields of kind `yen.types.secret` are redacted)."
            "yen.inventory"
          ]
          ++ map (k: "yen.inventory.${k}") kinds
          ++ [
            "# 4. The schema: kinds with their fields and sinks, kits with their roles."
            ":p yen.schema.kinds"
            "# 5. Where each aspect is active (`true`) or not (`false`), per scope."
            "builtins.attrNames yen.active"
            "activeOn ${str onPair.scope}"
            "# 6. Why is an aspect active on a scope? The proof lists the rules that fired."
            ":p yen.explain ${str onPair.aspect} ${str onPair.scope}"
            "# ...and why is one not active? `whyNot` names the missing facts."
            ":p (yen.explain ${str offPair.aspect} ${str offPair.scope}).whyNot"
            "# 7. Blast radius: the scopes that read from this one."
            ":p yen.impact ${str onPair.scope}"
            "# 8. Fleet invariants (top-level `yen.invariants` plus inline `aspect.invariant` / `role.invariant`):"
            ":p yen.check.violations"
            "yen.check.certified"
            ":p yen.check.seal"
            "# 9. The derivation certificate (null when the fleet has no invariants)."
            "# `yen.datalog.verifyCertificate` checks it again, independently."
            "yen.check.certificate == null"
            "# 10. Stored questions (`yen.queries`), each called with `{ }` or its parameters."
            "builtins.attrNames yen.ask"
          ]
          ++ (if queries == [ ] then [ ] else [ ":p yen.ask.${b.head queries} { }" ])
          ++ [
            "# 11. The dependency graph: one edge per sink value that flows between scopes."
            "builtins.length yen.graph.edges"
          ]
          ++ (if yen.graph.edges == [ ] then [ ] else [ ":p builtins.head yen.graph.edges" ])
          ++ [
            "# 12. The Datalog facts behind every answer, and the settings of each aspect."
            "builtins.length yen.facts"
            ":p yen.settings"
            "# 13. The scope ids that `explain` and `impact` take."
            "scopes"
          ]
          ++ (
            if nixpkgs then
              [
                "# 14. This fleet builds NixOS systems. `yen.out`, `yen.targets`, `yen.warnings`,"
                "# and `yen.declaredIn` need its flake inputs (nixpkgs, home-manager), which this"
                "# browser does not have. Run them on your own machine (see the end of the tour)."
              ]
            else
              [
                "# 14. The fleet outputs, the per-instance target modules, and dead-sink warnings."
                ":p yen.out"
                "builtins.attrNames yen.targets"
                ":p yen.warnings"
                "# 15. Which file declared each kind, instance, and aspect."
                ":p yen.declaredIn"
              ]
          )
          ++ (
            if checks then
              [
                "# The checks of this documentation page."
                ":p checks"
              ]
            else
              [ ]
          )
          ++ [
            "#"
            "# ── Edit and reload ─────────────────────────────────────────────"
            "# Edit a file in Neovim on the left and save it with :w."
            "# Then type :r here. The REPL reads the files again and `yen` shows your change."
            "# :p help shows this tour again. :? lists every REPL command."
            "# On your own machine, run `nix repl` in a Yen flake and type `:lf .` to get the same `yen`."
            "#"
            "# ── Yen 2.0 highlights ───────────────────────────────────────────"
            "# - `std.modules.nixos`: zero-boilerplate NixOS, embedded/standalone HM, and Darwin outputs."
            "# - `yen.cycle.block`: boundary middleware blocking listed sinks (used by `home.intercept`)."
            "# - Reactive `cycle = { tree, ... }:`: query `tree.instances yen.kinds.host` directly (no `tree = [ ... ]` echo)."
            "# - Inline `invariant` on aspects/roles and direct `yen.facts.has kit.roles.r H` (no `_member`)."
          ]
        )
      )
        (firstOr placeholder (b.filter (p: p.on) pairs))
        (firstOr placeholder (b.filter (p: !p.on) pairs))
        (b.attrNames yen.queries)
        # the first kind that has instances, for a one-level look inside the inventory
        (
          firstOr [ ] (
            map (k: [ k ]) (b.filter (k: k != "root" && yen.inventory.${k} != { }) (b.attrNames yen.inventory))
          )
        )
    )
      (pairsOf yen);
  # Helpers in scope next to `yen`.
  helpers = yen: {
    scopes = map (s: s.id) yen.scopes;
    # The aspects active on one scope id.
    activeOn = id: b.filter (a: yen.active.${a}.${id} or false) (b.attrNames yen.active);
  };
  fleetScope =
    {
      yen,
      nixpkgs,
      checks ? null,
    }:
    {
      inherit yen;
      help = tour {
        inherit yen nixpkgs;
        checks = checks != null;
      };
    }
    // helpers yen
    // (if checks == null then { } else { inherit checks; });
  pageScope =
    p:
    if p ? yen then
      fleetScope {
        inherit (p) yen checks;
        nixpkgs = false;
      }
    else
      {
        inherit (p) checks;
        help = lines [
          "# This page has no example fleet, only the checks that keep it true."
          ":p checks"
          "# Edit page.nix on the left, save it with :w, and type :r here to evaluate it again."
          "# :? lists every REPL command."
        ];
      };
  # What tmux types when the REPL starts: the verdict, the inventory, the certificate when the
  # fleet has invariants, and then the tour.
  startOf =
    yen:
    [
      "yen.ok"
      "yen.inventory"
    ]
    ++ (if yen.check.certificate == null then [ ] else [ ":p yen.check.certificate" ])
    ++ [ ":p help" ];
  pageDirs = b.attrNames (b.readDir (root + "/docs/examples"));
in
{
  inherit page;

  template = {
    names = b.attrNames templates;
    eval = templateEval;
  };

  repl = {
    page = pageDir: pageScope (page pageDir);
    template =
      args:
      fleetScope {
        yen = templateEval args;
        inherit (templates.${args.name}) nixpkgs;
      };
  };

  start = {
    pages = b.listToAttrs (
      map (n: {
        name = n;
        value = (p: if p ? yen then startOf p.yen else [ ":p help" ]) (page (root + "/docs/examples/${n}"));
      }) pageDirs
    );
    templates = b.mapAttrs (
      name: _:
      startOf (templateEval {
        inherit name;
      })
    ) templates;
  };
}
