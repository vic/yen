# Entry point of the "Try it" drawer: what a browser guest evaluates.
#   page pageDir: one documentation page, without the docs fleet engine.
#     `checks`: the page module called with the arguments the docs fleet gives it.
#     `yen`: the page's example files (`_files`) as a Yen fleet.
#   template.eval: every starter template, evaluated as its flake does (`dir/modules`) but
#     without nixpkgs. ../default.nix checks every one.
#   repl.page / repl.template: the scope of the guest's `nix repl` (`yen`, `checks`, the `help`
#     tour, and small helpers). `:r` in the REPL evaluates it again, so edits show at once.
#   start: the REPL lines tuios types when the guest starts, per page and template.
#   docs: the Markdown tour opened in its own tuios pane, per page and template.
#     ../flake.nix publishes both in pins.json.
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
  # The Markdown tour opened in the `docs` tuios pane (never clutters `/w` or the REPL).
  # Examples use names from this fleet.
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
          b.concatLists [
            [
              "# Yen REPL Tour"
              ""
              "`yen` holds the evaluation of the files in `editor`. Type any command below in `repl`."
              "Type `yen.` + `Tab` to list fields; `:p <value>` prints recursively."
              ""
              "## Edit and reload"
              ""
              "1. Edit a file in `editor` and save with `:w`."
              "2. Click `repl` and run `:r` to re-evaluate."
              "3. Press `q` here to close this pane."
              ""
              "## Inspect this fleet"
              ""
              "1. Type checks, sink merges, and invariants:"
              "   - `yen.ok`"
              "   - `:p yen.errors`"
              "2. Fleet inventory (`yen.types.secret` fields are redacted):"
              "   - `yen.inventory`"
            ]
            (map (k: "   - `yen.inventory.${k}`") kinds)
            [
              "3. Schema (kinds, fields, sinks, kits, roles):"
              "   - `:p yen.schema.kinds`"
              "4. Aspect activation per scope:"
              "   - `builtins.attrNames yen.active`"
              "   - `activeOn ${str onPair.scope}`"
              "5. Activation proofs (`explain` and `whyNot`):"
              "   - `:p yen.explain ${str onPair.aspect} ${str onPair.scope}`"
              "   - `:p (yen.explain ${str offPair.aspect} ${str offPair.scope}).whyNot`"
              "6. Blast radius (scopes reading from this one):"
              "   - `:p yen.impact ${str onPair.scope}`"
              "7. Invariants and derivation certificate:"
              "   - `:p yen.check.violations`"
              "   - `yen.check.certified`"
              "   - `:p yen.check.seal`"
              "   - `yen.check.certificate == null`"
              "8. Stored queries (`yen.queries`):"
              "   - `builtins.attrNames yen.ask`"
            ]
            (if queries == [ ] then [ ] else [ "   - `:p yen.ask.${b.head queries} { }`" ])
            [
              "9. Dependency graph and Datalog facts:"
              "   - `builtins.length yen.graph.edges`"
            ]
            (if yen.graph.edges == [ ] then [ ] else [ "   - `:p builtins.head yen.graph.edges`" ])
            [
              "   - `builtins.length yen.facts`"
              "   - `:p yen.settings`"
              "   - `scopes`"
            ]
            (
              if nixpkgs then
                [
                  "10. NixOS outputs:"
                  "   - This fleet needs flake inputs (`nixpkgs`, `home-manager`) not present in the browser."
                  "   - On your machine, run `nix repl` in a Yen flake and type `:lf .`."
                ]
              else
                [
                  "10. Fleet outputs, targets, warnings, and origins:"
                  "   - `:p yen.out`"
                  "   - `builtins.attrNames yen.targets`"
                  "   - `:p yen.warnings`"
                  "   - `:p yen.declaredIn`"
                ]
            )
            (
              if checks then
                [
                  "11. Documentation page checks:"
                  "   - `:p checks`"
                ]
              else
                [ ]
            )
            [
              ""
              "## Yen 2.0 highlights"
              ""
              "- `std.modules.nixos`: zero-boilerplate NixOS, embedded/standalone HM, and Darwin outputs."
              "- `yen.cycle.block`: boundary middleware blocking listed sinks (used by `home.intercept`)."
              "- Reactive `cycle = { tree, ... }:`: query `tree.instances yen.kinds.host` directly."
              "- Inline `invariant` on aspects/roles and direct `yen.facts.has kit.roles.r H`."
            ]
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
  pageOnlyDocs = lines [
    "# Yen Page Checks"
    ""
    "This page has no example fleet, only the checks that keep it true."
    ""
    "- `:p checks` — inspect every assertion on this page."
    "- Edit `page.nix` in `editor`, save with `:w`, then run `:r` in `repl`."
    "- Press `q` here to close this pane."
  ];
  replHelp = "See the docs pane for the guided tour. Edit files in editor (:w), then :r here to reload.";
  # Helpers in scope next to `yen`.
  helpers = yen: {
    scopes = map (s: s.id) yen.scopes;
    # The aspects active on one scope id.
    activeOn = id: b.filter (a: yen.active.${a}.${id} or false) (b.attrNames yen.active);
  };
  fleetScope =
    {
      yen,
      checks ? null,
    }:
    {
      inherit yen;
      help = replHelp;
    }
    // helpers yen
    // (if checks == null then { } else { inherit checks; });
  pageScope =
    p:
    if p ? yen then
      fleetScope {
        inherit (p) yen checks;
      }
    else
      {
        inherit (p) checks;
        help = replHelp;
      };
  # What tuios types when the REPL starts: only the live verdict, inventory, and certificate.
  startOf =
    yen:
    [
      "yen.ok"
      "yen.inventory"
    ]
    ++ (if yen.check.certificate == null then [ ] else [ ":p yen.check.certificate" ]);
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
      };
  };

  start = {
    pages = b.listToAttrs (
      map (n: {
        name = n;
        value = (p: if p ? yen then startOf p.yen else [ ":p checks" ]) (
          page (root + "/docs/examples/${n}")
        );
      }) pageDirs
    );
    templates = b.mapAttrs (
      name: _:
      startOf (templateEval {
        inherit name;
      })
    ) templates;
  };

  docs = {
    pages = b.listToAttrs (
      map (n: {
        name = n;
        value =
          (
            p:
            if p ? yen then
              tour {
                yen = p.yen;
                nixpkgs = false;
                checks = true;
              }
            else
              pageOnlyDocs
          )
            (page (root + "/docs/examples/${n}"));
      }) pageDirs
    );
    templates = b.mapAttrs (
      name: t:
      tour {
        yen = templateEval {
          inherit name;
        };
        nixpkgs = t.nixpkgs;
        checks = false;
      }
    ) templates;
  };
}
