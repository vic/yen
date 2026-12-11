# Public API surface of the Yen core engine.
# Every public export carries a `#:` documentation line parsed mechanically by docs tests.
self:
let
  h = self._core.helpers;
  t = self._core.types;
  r = self._core.reduce;
  s = self._core.select;
  c = self._core.cycle;
  g = self._core.graphs;
  d = self._core.datalog;
  q = self._core.sql;
  dr = self._core.datalog_ref;
  e = self._engine.run;

  typesPublic = {
    #: yen.types.str :: Type -- a string
    inherit (t) str;
    #: yen.types.int :: Type -- an integer
    inherit (t) int;
    #: yen.types.number :: Type -- an int or float
    inherit (t) number;
    #: yen.types.bool :: Type -- a boolean
    inherit (t) bool;
    #: yen.types.port :: Type -- an integer TCP/UDP port (1..65535)
    inherit (t) port;
    #: yen.types.path :: Type -- a Nix path
    inherit (t) path;
    #: yen.types.attrs :: Type -- an attribute set
    inherit (t) attrs;
    #: yen.types.any :: Type -- any value
    inherit (t) any;
    #: yen.types.rawFunction :: Type -- a function passed verbatim without arg-filling
    inherit (t) rawFunction;
    #: yen.types.functionTo :: Type -> Type -- a function returning the given type
    inherit (t) functionTo;
    #: yen.types.kind :: Type -- a declared kind reference
    inherit (t) kind;
    #: yen.types.field :: Type -- a declared field reference
    inherit (t) field;
    #: yen.types.sink :: Type -- a declared sink reference
    inherit (t) sink;
    #: yen.types.aspect :: Type -- a declared aspect reference
    inherit (t) aspect;
    #: yen.types.kit :: Type -- a declared kit reference (call with `.bind { ... }` to bind typed `slots`)
    inherit (t) kit;
    #: yen.types.role :: Type -- a kit role or assembly role reference
    inherit (t) role;
    #: yen.types.selector :: Type -- an `at` selector or reference
    inherit (t) selector;
    #: yen.types.is :: (a -> bool) -> str -> Type -- custom predicate type with description
    inherit (t) is;
    #: yen.types.opt :: Type -> a -> Type -- optional type with default value
    inherit (t) opt;
    #: yen.types.maybe :: Type -> Type -- nullable type defaulting to null
    inherit (t) maybe;
    #: yen.types.listOf :: Type -> Type -- list whose elements all satisfy the inner type
    inherit (t) listOf;
    #: yen.types.attrsOf :: Type -> Type -- attrset whose values all satisfy the inner type
    inherit (t) attrsOf;
    #: yen.types.record :: Attrs -> Type -- typed record: checks each field and redacts secrets, also inside listOf/attrsOf; fills no defaults
    inherit (t) record;
    #: yen.types.recordWithDefaults :: Type -> a -> a -- recursively fill opt and maybe defaults inside record, listOf, and attrsOf schemas
    inherit (t) recordWithDefaults;
    #: yen.types.derive :: Type -> (inst -> a) -> Type -- field with derived default from instance
    inherit (t) derive;
    #: yen.types.combine :: Reducer -> Type -> Type -- field override combine strategy for per-parent overrides
    inherit (t) combine;
    #: yen.types.secret :: Type -> Type -- mark type sensitive for recursive SHA-256 redaction
    inherit (t) secret;
    #: yen.types.checkWith :: attrs -> str -> [ str ] -> Type -> a -> [ Error ] -- check value against type
    inherit (t) checkWith;
    #: yen.types.jsonSafe :: any -> any -- convert arbitrary Nix values (fns/drvs/refs) into JSON-safe structures
    inherit (t) jsonSafe;
  };

  reducePublic = {
    #: yen.reduce.list :: [ Element ] -> { value; errors; } -- collect emitted values as a list
    inherit (r) list;
    #: yen.reduce.set :: [ Element ] -> { value; errors; } -- deduplicated list by ref/value identity
    inherit (r) set;
    #: yen.reduce.flat :: [ Element ] -> { value; errors; } -- concatenate emitted list values
    inherit (r) flat;
    #: yen.reduce.one :: [ Element ] -> { value; errors; } -- require exactly one emitted element
    inherit (r) one;
    #: yen.reduce.maybe :: [ Element ] -> { value; errors; } -- require zero or one emitted element
    inherit (r) maybe;
    #: yen.reduce.last :: [ Element ] -> { value; errors; } -- keep the final element in deterministic order
    inherit (r) last;
    #: yen.reduce.merge :: [ Element ] -> { value; errors; } -- deep merge attrsets; error on leaf conflict
    inherit (r) merge;
    #: yen.reduce.deepMerge :: [ Element ] -> { value; errors; } -- recursively merge attrsets and concatenate lists; rightmost scalar wins
    inherit (r) deepMerge;
    #: yen.reduce.keyed :: (a -> str) -> [ Element ] -> { value; errors; } -- merge keyed entries; error on key clash
    inherit (r) keyed;
    #: yen.reduce.layers :: [ Element ] -> { value; errors; } -- ranked `{ rank; set; }` merge; error on equal-rank conflict
    inherit (r) layers;
    #: yen.reduce.elements :: [ Element ] -> { value; errors; } -- preserve full provenance records `{ from; aspect; origin; value; }`
    inherit (r) elements;
    #: yen.reduce.modules :: [ Element ] -> { value; errors; } -- wrap each module with deterministic provenance `key` for diamond-safe evalModules
    inherit (r) modules;
    #: yen.reduce.evalWith :: Attrs -> Value -> Value -- apply or partially apply callable values with extraArgs; return non-callables verbatim
    inherit (r) evalWith;
  };

  atPublic = {
    #: yen.at.any :: Selector -- matches every scope
    inherit (s) any;
    #: yen.at.none :: Selector -- matches no scope
    inherit (s) none;
    #: yen.at.all :: [ Selector ] -> Selector -- conjunction of selectors
    inherit (s) all;
    #: yen.at.anyOf :: [ Selector ] -> Selector -- disjunction of selectors
    inherit (s) anyOf;
    #: yen.at.not :: Selector -> Selector -- negation of selector
    inherit (s) not;
    #: yen.at.kind :: KindRef -> Selector -- match scopes of kind (or sub-kind via extends)
    inherit (s) kind;
    #: yen.at.where :: Attrs -> Selector -- schema-checked field matchers on target node
    inherit (s) where;
    #: yen.at.parent :: Selector -> Selector -- immediate parent satisfies selector
    inherit (s) parent;
    #: yen.at.under :: Selector -> Selector -- some strict ancestor satisfies selector
    inherit (s) under;
    #: yen.at.nearest :: KindRef -> Selector -> Selector -- nearest ancestor-or-self of kind satisfies selector
    inherit (s) nearest;
    #: yen.at.child :: Selector -> Selector -- all immediate children satisfy selector
    inherit (s) child;
    #: yen.at.has :: Selector -> Selector -- some descendant satisfies selector
    inherit (s) has;
    #: yen.at.sibling :: Selector -> Selector -- some sibling satisfies selector
    inherit (s) sibling;
    #: yen.at.via :: FieldRef -> Selector -> Selector -- follow declared ref field and match target
    inherit (s) via;
    #: yen.at.targetOf :: FieldRef -> Selector -> Selector -- reverse-ref relational join via Datalog index
    inherit (s) targetOf;
    #: yen.at.rule :: ({ S, ... } -> Rule) -> Selector -- pure-Nix Datalog rule selector with zero strings
    inherit (s) rule;
    #: yen.at.pred :: str -> (scope -> bool) -> Selector -- labeled predicate escape hatch
    inherit (s) pred;
    #: yen.at.self :: Matcher -- refers to root scope/instance under test across axes/hops
    inherit (s) self;
    #: yen.at.neq :: a -> Matcher -- field value != a
    inherit (s) neq;
    #: yen.at.gt :: comparable -> Matcher -- field value > comparable
    inherit (s) gt;
    #: yen.at.gte :: comparable -> Matcher -- field value >= comparable
    inherit (s) gte;
    #: yen.at.lt :: comparable -> Matcher -- field value < comparable
    inherit (s) lt;
    #: yen.at.lte :: comparable -> Matcher -- field value <= comparable
    inherit (s) lte;
    #: yen.at.oneOf :: [ a ] -> Matcher -- field value matches one element
    inherit (s) oneOf;
    #: yen.at.contains :: a -> Matcher -- list contains matching item or string contains substring
    inherit (s) contains;
    #: yen.at.nonEmpty :: Matcher -- non-empty list, attrset, or string
    inherit (s) nonEmpty;
    #: yen.at.exists :: Matcher -- non-null value
    inherit (s) exists;
    #: yen.at.isNull :: Matcher -- value is null
    inherit (s) isNull;
    #: yen.at.matches :: str -> Matcher -- regex match on string field
    inherit (s) matches;
  };

  cyclePublic = {
    #: yen.cycle.wrap :: { before?; after?; afterWith?; boundary?; } -> Middleware -- create Cycle.js source/sink interceptor
    inherit (c) wrap;
    #: yen.cycle.compose :: [ Middleware ] -> Middleware -- compose Cycle middlewares outer-to-inner
    inherit (c) compose;
    #: yen.cycle.apply :: Middleware -> Component -> Component -- apply middleware to a `sources -> sinks` component
    inherit (c) apply;
    #: yen.cycle.interceptTree :: { onRequest?; onResponse?; } -> Middleware -- intercept Tree Driver requests and responses
    inherit (c) interceptTree;
    #: yen.cycle.isolateSource :: SinkRef -> (a -> b) -> Middleware -- transform the incoming source of a sink; a string names nothing
    inherit (c) isolateSource;
    #: yen.cycle.isolateSink :: SinkRef -> (sources -> a -> b) -> Middleware -- transform outgoing emissions on a sink
    inherit (c) isolateSink;
    #: yen.cycle.redirect :: SinkRef -> SinkRef -> (sources -> a -> b) -> Middleware -- redirect emissions from one sink to another
    inherit (c) redirect;
    #: yen.cycle.filterSink :: SinkRef -> (sources -> a -> bool) -> Middleware -- keep only matching emissions on a sink
    inherit (c) filterSink;
    #: yen.cycle.wall :: [ SinkRef ] -> Middleware -- kind-boundary interceptor allowing only listed sinks upward
    inherit (c) wall;
    #: yen.cycle.block :: [ SinkRef ] -> Middleware -- kind-boundary interceptor blocking listed sinks from crossing upward
    inherit (c) block;
    #: yen.cycle.onBoundary :: (ctx -> elem -> elem | null) -> Middleware -- custom upward sink boundary interceptor
    inherit (c) onBoundary;
  };
in
{
  #: yen.eval :: ModuleSpec -> Result -- evaluate a Yen fleet (`{ args ? {}; modules; }` or bare module/list/path)
  inherit (e) eval;
  #: yen.mkFlake :: Attrs -> ModuleSpec -> Attrs -- evaluate fleet and return fail-closed flake outputs plus `.#yen` inspection handle
  inherit (e) mkFlake;
  #: yen.at :: Attrs -- closed relational Datalog-backed selector algebra (`where`, `under`, `parent`, `nearest`, `has`, `child`, `sibling`, `via`, `targetOf`, `rule`, `self`)
  at = atPublic;
  #: yen.cycle :: Attrs -- Cycle.js reactive middleware and source/sink/tree interception combinators
  cycle = cyclePublic;
  #: yen.types :: Attrs -- unified schema and recursive secret redaction type system
  types = typesPublic;
  #: yen.reduce :: Attrs -- built-in sink and field reducers (`list`, `set`, `flat`, `one`, `maybe`, `last`, `merge`, `keyed`, `layers`, `elements`, `modules`)
  reduce = reducePublic;
  #: yen.graphs :: Attrs -- graph algorithms (`fromEdges`, `nodesOf`, `reverseGraph`, `reachFrom`, `cycles`, `topo`, `sccs`, `waves`)
  graphs = {
    #: yen.graphs.fromEdges :: [ Edge ] -> Graph -- build adjacency map from edge list `{ from; to; }`
    inherit (g) fromEdges;
    #: yen.graphs.nodesOf :: Graph -> [ str ] -- list all vertices in a graph
    inherit (g) nodesOf;
    #: yen.graphs.reverseGraph :: Graph -> Graph -- transpose all directed edges
    inherit (g) reverseGraph;
    #: yen.graphs.reachFrom :: Graph -> str -> [ str ] -- all vertices reachable from a starting vertex
    inherit (g) reachFrom;
    #: yen.graphs.cycles :: Graph -> [ [ str ] ] -- list strongly connected cycles in a graph
    inherit (g) cycles;
    #: yen.graphs.topo :: Graph -> [ str ] -- deterministic topological order of an acyclic graph
    inherit (g) topo;
    #: yen.graphs.sccs :: Graph -> [ [ str ] ] -- Kosaraju strongly connected components in reverse topological order
    inherit (g) sccs;
    #: yen.graphs.waves :: Graph -> [ [ str ] ] -- group DAG nodes into parallel dependency waves
    inherit (g) waves;
  };
  #: yen.sql :: { select?; from?; where?; notExists?; } -> Rule -- SQL words for a rule body: `from` joins on shared variables, `where` filters, `notExists` negates, `select` names the row
  inherit (q) sql;
  #: yen.datalog :: Attrs -- Tupu-inspired semi-naive stratified + WFS Datalog solver, aggregates, certificate verifier, and proof explorer
  datalog = {
    #: yen.datalog.solveProgram :: [ RuleFn ] -> [ Literal ] -> Result -- solve `{ X, ... }:` rules over ground literals built from refs; a hand-written list is `not-a-literal`
    inherit (dr) solveProgram;
    #: yen.datalog.solveProgramWith :: { budget?; } -> [ RuleFn ] -> [ Literal ] -> Result -- `solveProgram` with a derivation budget
    inherit (dr) solveProgramWith;
    #: yen.datalog.verifyCertificate :: [ Rule ] -> Cert -> bool -- independently verify a WFS/stratified certificate
    inherit (d) verifyCertificate;
    #: yen.datalog.why :: [ Rule ] -> Model -> Literal -> [ Proof ] -- return derivation justifications for a true atom
    inherit (dr) why;
    #: yen.datalog.proof :: [ Rule ] -> Model -> Cert -> Literal -> Proof -- return full proof tree for a derived atom
    inherit (dr) proof;
    #: yen.datalog.whyNot :: [ Rule ] -> Model -> Literal -> [ Reason ] -- explain why an atom was not derived
    inherit (dr) whyNot;
    #: yen.datalog.judge :: Model -> Literal -> Literal -> str -- classify two competing literals (`supported`, `refuted`, `both`, `unknown`, `neither`)
    inherit (dr) judge;
    #: yen.datalog.count :: AggSpec -> Agg -- Datalog count aggregate
    inherit (d) count;
    #: yen.datalog.sum :: AggSpec -> Agg -- Datalog sum aggregate
    inherit (d) sum;
    #: yen.datalog.min :: AggSpec -> Agg -- Datalog minimum aggregate
    inherit (d) min;
    #: yen.datalog.max :: AggSpec -> Agg -- Datalog maximum aggregate
    inherit (d) max;
  };
  #: yen.same :: a -> a -> bool -- structural ref identity comparison (never use raw string comparisons)
  inherit (h) same;
  #: yen.refKey :: Ref -> str -- deterministic canonical key string for any Yen ref
  inherit (h) refKey;
  #: yen.pointing :: FieldRef -> Attrs -> Scope -> Attrs -- filter instances whose `fieldRef` points to `parent`
  inherit (h) pointing;
  #: yen.matching :: FieldRef -> Attrs -> SpawnMatcher -- spawn instances whose selector field matches parent (checks spawn-stratification)
  inherit (h) matching;
  #: yen.cascade :: FieldRef -> [ Scope ] -> a -- read first non-null field value across prioritized scopes
  inherit (h) cascade;
  #: yen.many :: [ a ] -> MultiEmit -- emit 0..N separate elements into a sink
  inherit (h) many;
  #: yen.lit :: a -> LitEmit -- emit a raw value (e.g. function) without Yen arg-filling
  inherit (h) lit;
  #: yen.emit :: SinkRef -> a -> DynamicEmit -- emit an element to a sink identified by SinkRef
  inherit (h) emit;
  #: yen.err :: str -> str -> Error -- create a fixable error record `{ from; error; code; }`
  inherit (h) err;
  #: yen.errWith :: str -> str -> Attrs -> Error -- create a structured error record with `{ code; fix; near?; path?; }`
  inherit (h) errWith;
  #: yen.near :: str -> [ str ] -> [ str ] -- Levenshtein top-3 suggestions
  inherit (h) near;
  #: yen.renderKind :: [ str ] -> str -- render canonical kind path list `[ "host" "user" ]` as `"host.user"`
  inherit (h) renderKind;
  #: yen.isRef :: any -> bool -- true when value is any Yen reference
  inherit (h) isRef;
}
