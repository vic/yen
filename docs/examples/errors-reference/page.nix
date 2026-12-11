# Reference: Complete engine error code catalog — mechanically verified against ALL `code = "..."` in `lib/`!
{
  yen,
  rootDir,
  ...
}:
let
  b = builtins;

  nixFilesIn =
    dir:
    b.concatLists (
      b.attrValues (
        b.mapAttrs (
          name: kind:
          if kind == "directory" then
            nixFilesIn (dir + "/${name}")
          else if b.match ".*\\.nix" name != null then
            [ (dir + "/${name}") ]
          else
            [ ]
        ) (b.readDir dir)
      )
    );

  extractCodesFromFile =
    file:
    b.concatMap (
      line: (m: if m != null then [ (b.head m) ] else [ ]) (b.match ".*code = \"([a-z0-9-]+)\".*" line)
    ) (b.filter b.isString (b.split "\n" (b.readFile file)));

  allLibCodes = b.foldl' (acc: c: if b.elem c acc then acc else acc ++ [ c ]) [ ] (
    b.sort (x: y: x < y) (b.concatMap extractCodesFromFile (nixFilesIn (rootDir + "/lib")))
  );

  documented = {
    agg-cycle = "Aggregate depends recursively on its own SCC stratum in a Datalog program.";
    bad-assembly = "Malformed `yen.assemblies.<name>` declaration (must invoke a declared kit ref).";
    bad-extends = "Invalid `extends` target on a kind declaration (must be a declared KindRef).";
    bad-field-ref = "Selector `via` or `targetOf` received a non-FieldRef or undeclared field reference.";
    bad-instance = "Malformed instance value under `yen.<kind>.<name>` (expected attribute set).";
    bad-module = "Invalid module shape (expected attribute set, function, path, or list thereof).";
    bad-provider = "Invalid `provides.fields` declaration or dynamic/downward selector on a provider role.";
    bad-query = "Malformed query passed to `.#yen.ask` or `.#yen.impact`.";
    bad-selector = "Invalid selector expression passed to `at` or combinator.";
    bad-settings = "Malformed `settings` schema declaration on an aspect.";
    bad-sink = "Malformed sink declaration (missing valid reducer or invalid `into`/`intoParent`).";
    bad-sink-forward = "Sink forwarding rule in `into`/`intoParent` supplied `at` without `emit`.";
    bad-spawns = "Invalid `spawns` entry on a kind (must return an attribute set of instances or `matching`).";
    bad-type = "Invalid type descriptor used in a kind field or aspect settings schema.";
    data-provider-cycle = "Circular field dependency detected across Stage 2 `provides.fields` providers.";
    datalog-budget = "Datalog evaluation exceeded configured iteration or tuple budget guard.";
    dead-sink = "Warning/check: sink was declared and routed into without `allowOrphan` or `into` consumer.";
    error = "Generic error record created via `yen.err`.";
    extends-cycle = "Cycle detected in `yen.kinds.<k>.extends` inheritance chain.";
    import-cycle = "Cycle detected across module `imports`.";
    invariant-data = "Invariant referenced an opaque (non-relational) field value.";
    key-conflict = "Two elements emitted the same key into a `yen.reduce.keyed` sink.";
    kit-cycle = "Circular dependency across `yen.kits.<k>.parts`.";
    layer-conflict = "Two emissions at equal specificity rank conflicted in `yen.reduce.layers`.";
    maybe = "More than one element emitted into a `yen.reduce.maybe` sink.";
    merge-conflict = "Incompatible leaf values collided in a `yen.reduce.merge` sink.";
    missing-export = "Kit assembly failed to produce a declared export key.";
    missing-field = "Required field omitted on an instance declaration.";
    missing-setting = "Required setting omitted when activating an aspect or kit assembly.";
    name-collision = "Kind name, sink name, or field name collided within the same namespace.";
    not-a-sink-ref = "A `yen.cycle` combinator (`isolateSource`, `isolateSink`, `redirect`, `filterSink`, `wall`, `block`) or `yen.emit` got a string or non-SinkRef value where a sink ref belongs.";
    not-a-literal = "A Datalog literal or `when` entry was a hand-written list, not built from refs (`yen.relations.<r> term…`, `yen.facts…`, `A.neq B`).";
    not-a-rule = "A `yen.datalog` rule was not a `{ X, ... }:` function.";
    not-middleware = "`yen.cycle.compose`, `apply`, a kind `intercept`, or an aspect `wrap` got a value that is not `yen.cycle` middleware.";
    not-ground = "A `yen.datalog` fact or a check question had a variable where a ref or value belongs.";
    not-one-scope = "A check question named an instance with no scope or with many scopes.";
    not-selector = "Expected a selector expression in `at`.";
    one = "Zero or more than one element emitted into a `yen.reduce.one` sink.";
    orphan-sink = "Emission targeted a sink that has no consumer (`into`, `intoParent`, or `allowOrphan`).";
    reduce-type = "Emitted element type is incompatible with the sink's reducer (e.g. non-list for `yen.reduce.flat`).";
    role-cardinality = "Assembly role binding violated the kit role's `min` or `max` cardinality.";
    selector-key = "Unsupported or unknown key inside a selector matcher.";
    slot-missing = "Required typed slot on a kit was not bound via `.bind { ... }`.";
    slot-type-mismatch = "Bound slot value failed the kit slot's declared type check.";
    spawn-stratification = "A `yen.matching` spawn predicate depended circularly on spawned tree state.";
    two-answers = "Conflicting definitions for the same leaf key across modules.";
    type-mismatch = "Field, setting, or value failed schema type validation.";
    unknown-field = "Reference or assignment to an undeclared field on a kind.";
    unknown-instance = "Reference or name did not match any declared instance of the expected kind.";
    unknown-key = "Unknown key inside a structured declaration (`yen.kinds`, `yen.aspects`, etc.).";
    unknown-kind = "Reference to an undeclared kind.";
    unknown-kit = "Assembly referenced an undeclared kit.";
    unknown-module-key = "Top-level module attribute outside `{ yen; imports; }` was supplied.";
    unknown-role = "Assembly bound a role name not declared by its kit.";
    unknown-setting = "Unknown setting key passed to an aspect or kit assembly.";
    unknown-sink = "Aspect or forwarding rule referenced an undeclared sink.";
    unsafe-rule = "Datalog rule contains a head or negated variable unbound by any positive body atom.";
  };

  undocumented = b.filter (c: !(documented ? ${c})) allLibCodes;
  stale = b.filter (c: !(b.elem c allLibCodes)) (b.attrNames documented);

  rows = b.concatStringsSep "\n" (
    map (c: "| `${c}` | ${documented.${c}} |") (b.attrNames documented)
  );
in
{
  yen.page.errors-reference = {
    title = "Error Codes Reference";
    section = yen.section.reference;
    target = "docs/errors-reference.md";
    order = 40;
    summary = "Every structured error code emitted by the Yen engine, mechanically verified against `lib/`.";
    checks = {
      zero-undocumented-codes = undocumented == [ ];
      zero-stale-codes = stale == [ ];
      scanned-codes-nonempty = b.length allLibCodes >= 35;
    };
    body = ''
      Every engine error is a structured record `{ from; error; code; fix; near?; path?; }` — never an opaque `throw` or `abort`.

      | Code | Meaning |
      | :--- | :--- |
      ${rows}
    '';
  };
}
