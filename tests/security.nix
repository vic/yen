# Security, redaction, seal, dead-sink warnings, and fail-closed `opaque` gate tests.
self:
let
  b = builtins;
  inherit (self.tests._shared)
    yen
    eq
    yes
    no
    ;
  h = self._core.helpers;

  secretFleet = yen.eval (
    {
      yen,
      ...
    }:
    {
      yen.kinds.root.spawns.host = _: yen.host;
      yen.kinds.host = {
        fields = {
          token = yen.types.secret yen.types.str;
          keys = yen.types.listOf (yen.types.secret yen.types.str);
          maybePw = yen.types.maybe (yen.types.secret yen.types.str);
          mapSec = yen.types.attrsOf (yen.types.secret yen.types.str);
        };
        kinds.svc.fields.apiKey = yen.types.secret yen.types.str;
        sinks.unused.reduce = yen.reduce.list;
      };
      yen.host.web = {
        token = "SUPER-SECRET-1";
        keys = [ "SUPER-SECRET-2" ];
        maybePw = "SUPER-SECRET-3";
        mapSec.db = "SUPER-SECRET-4";
        svc.api.apiKey = "SUPER-SECRET-5";
      };
      yen.aspects.deadEmitter = {
        at = yen.host.web;
        unused = "orphan-warning-test";
      };
    }
  );

  dumped = b.toJSON {
    inherit (secretFleet)
      inventory
      facts
      errors
      ;
    scopes = map (
      s:
      b.removeAttrs s [
        "__scope"
        "__instRef"
        "ref"
      ]
    ) secretFleet.scopes;
    seal = secretFleet.check.seal;
  };

  # Opaque field queried by an invariant MUST fail closed (`opaque` non-empty, `invalid-flake-errors`!)
  opaqueFleet = yen.eval (
    { yen, ... }:
    {
      yen.kinds.root.spawns.host = _: yen.host;
      yen.kinds.host.fields.blob = yen.types.attrs;
      yen.host.h1.blob = {
        nested = 1;
      };
      yen.invariants.check-blob = { H, V }: {
        bad = H;
        pos = [ (yen.facts.host.blob H V) ];
      };
    }
  );

  # Opaque field NOT queried by any invariant MUST pass cleanly!
  opaqueUnused = yen.eval (
    { yen, ... }:
    {
      yen.kinds.root.spawns.host = _: yen.host;
      yen.kinds.host.fields.legacyPackages = yen.types.attrs;
      yen.host.h1.legacyPackages = {
        hello = "pkg";
      };
    }
  );
in
{
  secret-1-not-leaked = no (h.hasInfix "SUPER-SECRET-1" dumped);
  secret-2-list-not-leaked = no (h.hasInfix "SUPER-SECRET-2" dumped);
  secret-3-maybe-not-leaked = no (h.hasInfix "SUPER-SECRET-3" dumped);
  secret-4-attrs-not-leaked = no (h.hasInfix "SUPER-SECRET-4" dumped);
  secret-5-nested-kind-not-leaked = no (h.hasInfix "SUPER-SECRET-5" dumped);
  seal-binds-engine-hash = eq secretFleet.check.seal.binding.engine self._meta.engineHash;
  dead-sink-warning-emitted = eq (b.head secretFleet.warnings).code "dead-sink";
  opaque-queried-fails-closed = no opaqueFleet.ok;
  opaque-in-flake-errors = yes (opaqueFleet.flake.invalid-flake-errors.opaque != [ ]);
  opaque-unqueried-passes = yes opaqueUnused.ok;
  no-legacy-data-alias = yes (!(secretFleet ? data) && secretFleet ? inventory);
}
