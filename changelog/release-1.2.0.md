# Yen 1.2.0 Release Notes & Migration Guide (`1.1.0` → `1.2.0`, unreleased)

Yen 1.2.0 finishes the ref-only model and gathers the whole API on one object.

- **`yen` is the API.** A module takes `{ yen, ... }` and nothing else from Yen: `yen.at`, `yen.types`, `yen.reduce`, `yen.cycle`, `yen.datalog`, `yen.graphs`, and the new `yen.sql` sit next to your kinds, instances, and relations.
- **No string references.** Datalog rules, facts, and check questions are built from refs. A hand-written list such as `[ "web" "api" ]` is refused.
- **No silent skips.** A wrong argument fails the fleet with a structured error, where 1.1.0 ignored it.
- **SQL words for rules.** `yen.sql` writes a rule body with `select`, `from`, `where`, and `notExists`.

---

## Highlights in 1.2.0

- **`yen.sql`:** the same rule in SQL words. `from` lists rows, a variable shared by two rows joins them, `where` filters with comparisons, `notExists` negates rows, and `select` names the produced row. It works in `yen.relations` (recursion included), `yen.invariants`, and `yen.at.rule`, and mixes freely with Datalog rules.

- **One rule compiler:** `yen.relations`, `yen.invariants`, `yen.at.rule`, and `yen.datalog` read rules the same way, so a rule that works in one place works in all of them.

- **Check questions by reference:** `result.check.bad.<invariant> host` builds the violation row of an invariant. `result.check.why`, `whyNot`, `proof`, and `judge` take that row or any relation row, and they answer in fleets without invariants too.

- **Every public symbol is tested:** the API reference fails when a documented `yen.<symbol>` has no test or example.

- **New error codes:** `not-a-literal`, `not-a-rule`, `not-ground`, `not-one-scope`, `not-a-sink-ref`, and `not-middleware`. See the error reference.

---

## Moving from `1.1.0` to `1.2.0`

### 1. Take only `yen` in module arguments

Yen no longer passes `at`, `types`, `reduce`, `cycle`, `datalog`, or `sql` as module arguments, and `yen.lib` is gone. Read each one from `yen`:

```nix
# 1.1.0
{ yen, at, types, reduce, cycle, ... }:
{
  yen.kinds.host.fields.cores = types.opt types.int 1;
  yen.kinds.host.sinks.ports.reduce = reduce.list;
  yen.aspects.big.at = yen.kinds.host.where { cores = at.gte 8; };
  yen.kinds.guest.intercept = [ (cycle.redirect …) ];
  yen.queries.waves.answer = { result }: yen.lib.graphs.waves …;
}

# 1.2.0
{ yen, ... }:
{
  yen.kinds.host.fields.cores = yen.types.opt yen.types.int 1;
  yen.kinds.host.sinks.ports.reduce = yen.reduce.list;
  yen.aspects.big.at = yen.kinds.host.where { cores = yen.at.gte 8; };
  yen.kinds.guest.intercept = [ (yen.cycle.redirect …) ];
  yen.queries.waves.answer = { result }: yen.graphs.waves …;
}
```

| `1.1.0` | `1.2.0` |
| --- | --- |
| argument `at`, `types`, `reduce`, `cycle`, `datalog` | `yen.at`, `yen.types`, `yen.reduce`, `yen.cycle`, `yen.datalog` |
| `yen.lib.<name>` (`same`, `pointing`, `many`, `matching`, `graphs`, …) | `yen.<name>` |
| `(import yen-src).lib.<name>` outside a fleet | `(import yen-src).<name>` |

Your own `args` (for example `std`, `inputs`, `pkgs`) still arrive as module arguments.

The same applies to `std` kit files: a kit written as `{ types, ... }:` becomes `{ yen, ... }:` and reads `yen.types`.

### 2. Rename kinds that shadow the API

A top-level kind lives at `yen.<kind>`, so it may not use a name of the API or of a ref section. These names now fail with `name-collision`:

`at`, `cascade`, `cycle`, `datalog`, `emit`, `err`, `errWith`, `eval`, `graphs`, `isRef`, `lit`, `many`, `matching`, `mkFlake`, `near`, `pointing`, `reduce`, `refKey`, `renderKind`, `same`, `sql`, `types`, `kinds`, `aspects`, `kits`, `assemblies`, `relations`, `facts`, `helpers`, `labels`.

1.1.0 passed the API as separate arguments, so the API names were free. In 1.2.0 such a kind would hide that part of the API, so it fails instead.

### 3. Build every rule literal from refs

A row in `pos`, `neg`, or an aggregate must come from `yen.relations.<r> term…` or `yen.facts.…`. A `when` entry must be a comparison such as `A.neq B` or `R.lt 2`. A hand-written list fails with `not-a-literal` in `yen.relations`, `yen.invariants`, and `yen.at.rule`. In 1.1.0 such a list went to the engine unchecked: it matched only internal engine facts that happened to use that string, never your relations.

```nix
# 1.1.0 (accepted, matched no relation)
yen.relations.ready = { X }: {
  head = yen.relations.ready X;
  pos = [ [ "web" X ] ];
};

# 1.2.0: every row is a ref
yen.relations.ready = { X }: {
  head = yen.relations.ready X;
  pos = [ (yen.facts.kind yen.kinds.host X) ];
};
```

### 4. `yen.datalog` takes rule functions and literals

The standalone solver now uses the same rule shape as `yen.relations`:

| `1.1.0` | `1.2.0` |
| --- | --- |
| `solveProgram ext rules facts` | `solveProgram rules facts` |
| `solveProgramWith { ext; budget; } rules facts` | `solveProgramWith { budget; } rules facts` |
| `solveRules rules facts` | removed: use `solveProgram rules facts` |
| rule `{ head = [ "serves" { var = "X"; } ]; pos = [ [ "web" { var = "X"; } ] ]; }` | rule `{ X }: { head = yen.relations.serves X; pos = [ (yen.relations.web X) ]; }` |
| fact `[ "web" "web-1" ]` | fact `yen.relations.web yen.host.web-1` |
| `model.holds [ "serves" "web-1" ]` | `model.holds (yen.relations.serves yen.host.web-1)` |
| `why`, `whyNot`, `proof`, `judge` on a list | the same functions on a literal |
| aggregate `out = { var = "N"; }` | `out = N` (a rule argument) |

`ext` is gone because it named external predicates by string; comparisons (`A.neq B`, `R.lt 2`, `S.matches "^prod"`) cover its use. Declare a relation the solver needs with no rules (`yen.relations.web = [ ];`) to get its ref. A list instead of a literal returns `not-a-literal` in `errors`, a rule that is not a function returns `not-a-rule`, and a fact with a variable returns `not-ground`. Outside a fleet, an instance stands for itself as `{ kind; name; }`.

The solver needs refs, so ask it from a stored query (`yen.queries.<name>.answer`), where `yen` is in scope.

### 5. Ask check questions by reference

```nix
# 1.1.0
result.check.whyNot [ "bad" "no-debug-in-prod" "host:api" ]

# 1.2.0
result.check.whyNot (result.check.bad.no-debug-in-prod yen.host.api)
result.check.why (yen.relations.reaches yen.host.laptop yen.host.vault)
```

An instance in a question stands for its one scope. An instance with no scope or several scopes fails with `not-one-scope`. In 1.1.0, a fleet without invariants answered every question with `[ ]` or `"neither"`; it now answers from the fleet facts.

### 6. `yen.cycle` takes sink refs and middleware only

| Call | `1.1.0` with a wrong argument | `1.2.0` |
| --- | --- | --- |
| `isolateSource "ports" f` | changed the source named `ports` | `not-a-sink-ref` |
| `isolateSink`, `filterSink`, `redirect` with a string | did nothing | `not-a-sink-ref` |
| `wall [ "out" ]` / kind `passUp = [ "out" ]` | blocked the sink | `not-a-sink-ref` |
| `compose [ 42 ]`, kind `intercept = [ 42 ]`, aspect `wrap = [ 42 ]` | evaluation error or nothing | `not-middleware` |

Use `yen.kinds.<kind>.sinks.<sink>` for every sink argument. A kind's `intercept` and `passUp` are checked when the kind is declared. An aspect `wrap` reports on the `errors` sink of its scope.

### 7. Optional: write rules with `yen.sql`

| SQL word | Datalog key |
| --- | --- |
| `select` | `head` (relation), `bad` (invariant), `scope` (`yen.at.rule`) |
| `from` | `pos` |
| `where` | `when` |
| `notExists` | `neg` |

```nix
yen.invariants.unique-addr = { A, B, IP }: yen.sql {
  select = A;
  from = [ (yen.facts.host.addr A IP) (yen.facts.host.addr B IP) ];
  where = [ (A.neq B) ];
};
```

An unknown word such as `wehre` is an evaluation error at the call.
