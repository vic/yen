# Verification: `sql` queries select the same scopes as their Datalog twins (JOIN, recursion, NOT EXISTS, WHERE, `yen.at.rule`).
{
  yen,
  yenPkg,
  std,
  ...
}:
let
  b = builtins;
  d = yen.helpers.docs;
  res = yenPkg.eval {
    args = {
      inherit std;
    };
    modules = [
      ./_files
      ./_files/_unique.nix
      d.stdOut
    ];
  };
  dupFleet = yenPkg.eval {
    args = {
      inherit std;
    };
    modules = [
      ./_files
      ./_files/_unique.nix
      ./_files/_strings.nix
      { yen.host.clone.addr = "198.51.100.10"; }
    ];
  };
  refusedFrom = map (e: e.from) (b.filter (e: e.code == "not-a-literal") dupFleet.errors);
  hosts = [
    "vault"
    "bastion"
    "laptop"
    "isolated"
  ];
  marked = var: b.filter (n: (res.out.nixos.${n}.environment.variables or { }) ? ${var}) hosts;
  dupBad = b.sort b.lessThan (map (v: "${v.invariant}:${v.at}") dupFleet.check.violations);
in
{
  yen.page.sql = {
    title = "SQL Queries";
    section = yen.section.datalog;
    target = "docs/yen.sql.md";
    order = 15;
    summary = "Write relations, invariants, and `at` selectors with SQL words: `select`, `from`, `where`, `notExists`.";
    checks = {
      eval-ok = res.ok;
      join-recursive-same-as-datalog =
        marked "SQL_VAULT" == marked "DATALOG_VAULT"
        &&
          marked "SQL_VAULT" == [
            "bastion"
            "laptop"
          ];
      not-exists-same-as-datalog =
        marked "SQL_LAST_HOP" == marked "DATALOG_LAST_HOP"
        &&
          marked "SQL_LAST_HOP" == [
            "vault"
            "isolated"
          ];
      at-rule-same-as-datalog =
        marked "SQL_JUMPER" == marked "DATALOG_JUMPER"
        &&
          marked "SQL_JUMPER" == [
            "bastion"
            "laptop"
          ];
      where-self-join-same-as-datalog =
        res.check.violations == [ ]
        && !dupFleet.ok
        &&
          dupBad == [
            "unique-addr:host:clone"
            "unique-addr:host:laptop"
            "unique-ip:host:clone"
            "unique-ip:host:laptop"
          ];
      string-literals-refused =
        !dupFleet.ok
        && b.length refusedFrom == 3
        && b.elem "relation:byString" refusedFrom
        && b.elem "invariant:by-string" refusedFrom;
    };
    body = ''
      `sql` writes the body of a rule with SQL words.
      It is a thin layer over the ${d.tupu}-inspired Datalog engine: each query becomes the same rule you would write by hand, so SQL and Datalog rules mix freely.

      | SQL word | Datalog key | Meaning |
      |---|---|---|
      | `select` | `head`, `bad`, `scope` | the row the rule produces |
      | `from` | `pos` | rows that must exist; a shared variable joins them |
      | `where` | `when` | comparisons such as `A.neq B` or `R.lt 2` |
      | `notExists` | `neg` | rows that must not exist |

      Every word takes refs and variables, never strings.

      ## JOIN and recursion

      A variable that appears in two `from` rows joins them.
      Below, `Y` joins a `route` row to a `jumpVia` row, and `route` reads itself to follow any number of hops:

      ${d.file ./_files/fleet.nix "modules/fleet.nix"}

      ${d.file ./_files/queries.nix "modules/queries.nix"}

      `bastion` reaches `vault` in one hop and `laptop` in two, so both get `SQL_VAULT`.
      `vault` and `isolated` have no `jumpVia`, so `notExists` selects them for `SQL_LAST_HOP`.
      Each SQL aspect selects the same hosts as its Datalog twin:

      ${d.output "nix eval .#nixos" res.out.nixos}

      ## WHERE in an invariant

      `where` filters joined rows.
      This self-join finds two different hosts with one address:

      ${d.file ./_files/_unique.nix "modules/unique.nix"}

      Add a host `clone` with the address of `laptop`, and both invariants refuse the fleet:

      ${d.output "violations" dupBad}

      ## Refs, never strings

      A row in `from`, `where`, or `notExists` is built from refs.
      A hand-written list names a relation by a string, so the fleet refuses it with `not-a-literal`, in a relation, an invariant, or an `yen.at.rule`:

      ${d.file ./_files/_strings.nix "modules/strings.nix"}

      Read [Derived Topology & Multi-Hop Rules](/datalog/relations-and-rules/) and [Whole-Fleet Rules & Lean 4 Proofs](/datalog/invariants-and-proofs/) for the Datalog forms.
    '';
  };
}
