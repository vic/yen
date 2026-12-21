# Behavior: placement rules for a datacenter, one per `yen.at` selector and matcher.
{
  yen,
  yenPkg,
  ...
}:
let
  b = builtins;
  d = yen.helpers.docs;
  res = yenPkg.eval ./_files/datacenter.nix;
  typo = yenPkg.eval [
    ./_files/datacenter.nix
    ./_files/_typo.nix
  ];
  # Scope ids where each rule is active.
  placed = b.mapAttrs (_: m: b.filter (k: m.${k}) (b.attrNames m)) res.active;
  db = "rack:eu1/host:db-eu";
  web = "rack:eu1/host:web-eu";
  gpu = "rack:us1/host:gpu-us";
  old = "rack:us1/host:old-us";
  ana = "${web}/person:ana";
  bo = "${old}/person:bo";
  hostRules = [
    "node-exporter"
    "big-builder"
    "zram"
    "low-parallelism"
    "debug-tools"
    "paging"
    "caddy"
    "pg-tuning"
    "login-shells"
    "backups"
    "memory-heavy"
  ];
  treeRules = [
    "gpu-power-budget"
    "rack-is-prod-only"
    "local-db-route"
    "eu-data-rules"
    "retired-host-notice"
    "prod-shell"
    "owner-sudo"
    "ana-on-web"
  ];
  sorted = b.sort b.lessThan;
in
{
  yen.page.placement-rules = {
    title = "Placement Rules for a Datacenter";
    section = yen.section.behavior;
    target = "docs/placement-rules.md";
    order = 15;
    summary = "Place exporters, tuning, backups, and access rules by hardware, environment, tags, and position in the rack tree, without naming a single host.";
    checks = {
      eval-ok = res.ok;
      field-matchers-place-host-rules =
        b.listToAttrs (
          map (r: {
            name = r;
            value = placed.${r};
          }) hostRules
        ) == {
          node-exporter = sorted [
            db
            web
            gpu
            old
          ];
          big-builder = [
            db
            gpu
          ];
          zram = [
            web
            old
          ];
          low-parallelism = [ old ];
          debug-tools = [
            gpu
            old
          ];
          paging = [
            db
            web
            gpu
          ];
          caddy = [ web ];
          pg-tuning = [ db ];
          login-shells = [
            web
            old
          ];
          backups = [
            db
            web
            gpu
          ];
          memory-heavy = [
            db
            gpu
          ];
        };
      tree-axes-place-rack-and-person-rules =
        b.listToAttrs (
          map (r: {
            name = r;
            value = placed.${r};
          }) treeRules
        ) == {
          gpu-power-budget = [ "rack:us1" ];
          rack-is-prod-only = [ "rack:eu1" ];
          local-db-route = [ web ];
          eu-data-rules = [ ana ];
          retired-host-notice = [ bo ];
          prod-shell = [ ana ];
          owner-sudo = [ ana ];
          ana-on-web = [ ana ];
        };
      where-typo-is-an-error-with-suggestion =
        !typo.ok && b.any (e: e.code == "unknown-field" && b.elem "cores" (e.near or [ ])) typo.errors;
    };
    body = ''
      A rule should say what kind of machine it wants, not which machines exist today.
      Here two racks hold four hosts, and people are spawned on the hosts that list them.
      Every aspect places itself with a selector; adding a host or a rack changes no rule.

      ${d.file ./_files/datacenter.nix "modules/datacenter.nix"}

      ## Rules on the host's own fields

      `yen.kinds.host.where { ... }` (or `yen.at.where` with `yen.at.kind`) compares fields.
      Numbers use `gt`, `gte`, `lt`, `lte`; refs use `neq` and `oneOf`; lists and strings use `contains`, `matches`, and `nonEmpty`; optional fields use `exists` and `isNull`.
      When a rule is not a field comparison, `yen.at.pred` takes a label and a function:

      ${d.output "where each host rule is active (nix eval .#yen.active)" (
        b.listToAttrs (
          map (r: {
            name = r;
            value = placed.${r};
          }) hostRules
        )
      )}

      ## Rules on position in the tree

      ${d.table
        [ "Rule" "Selector" "Reads as" ]
        [
          [
            "`gpu-power-budget`"
            "`yen.at.has S`"
            "a rack with some host below it that has a GPU"
          ]
          [
            "`rack-is-prod-only`"
            "`yen.at.child S`"
            "a rack whose hosts are all `prod`"
          ]
          [
            "`local-db-route`"
            "`yen.at.sibling S`"
            "a host that shares its rack with a storage host"
          ]
          [
            "`eu-data-rules`"
            "`yen.at.under S`"
            "a person anywhere below an `eu-west` rack"
          ]
          [
            "`retired-host-notice`"
            "`yen.at.parent S`"
            "a person whose host is being retired"
          ]
          [
            "`prod-shell`"
            "`yen.at.nearest kind S`"
            "a person whose closest host is `prod`"
          ]
          [
            "`owner-sudo`"
            "`yen.at.self` inside `parent`"
            "a person whose host names that same person as `owner`"
          ]
          [
            "`ana-on-web`"
            "`yen.person.ana.parent yen.host.web-eu`"
            "method-chaining shorthand for `yen.at.all [ yen.person.ana (yen.at.parent yen.host.web-eu) ]`"
          ]
        ]
      }

      ${d.output "where each tree rule is active" (
        b.listToAttrs (
          map (r: {
            name = r;
            value = placed.${r};
          }) treeRules
        )
      )}

      ## A misspelled field is an error, not an empty match

      `where` checks each field name against the kind, so a rule never silently matches nothing:

      ${d.file ./_files/_typo.nix "modules/many-cores.nix"}

      ${d.output "nix eval --json .#yen.errors" (
        map (e: {
          inherit (e) code error;
          near = e.near or [ ];
        }) typo.errors
      )}

      Next, see why a rule fired with [Blast Radius, Explain & Rollout Waves](/datalog/queries-and-graphs/).
    '';
  };
}
