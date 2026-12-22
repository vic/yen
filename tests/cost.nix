# Scaling and pay-per-use cost oracle tests:
# - 30-level aspect diamond (must deduplicate and stay linear)
# - 100-host fan-in sink reduction
# - 120-host `targetOf` reverse-ref relational join via Tupu indexed Datalog
# - 320-host nested matcher under an axis (one helper row per match, far below the derivation budget)
# - 0-invariant fleet incurs zero Datalog invariant work (`certificate == null`)
self:
let
  b = builtins;
  inherit (self.tests._shared) yen eq yes;
  h = self._core.helpers;

  # 30-level aspect diamond: a_i uses [ a_{i+1}, b_{i+1} ], b_i uses [ a_{i+1}, b_{i+1} ]
  diamond =
    k:
    yen.eval (
      { yen, ... }:
      {
        yen.kinds.root.spawns.host = _: yen.host;
        yen.kinds.host.sinks.items = {
          reduce = yen.reduce.list;
          into.out = { host, items, ... }: { items.${host.name} = items; };
        };
        yen.host.h0.use = [ yen.aspects.a0 ];
        yen.aspects =
          b.listToAttrs (
            b.concatLists (
              b.genList (i: [
                {
                  name = "a${toString i}";
                  value.use = [
                    yen.aspects."a${toString (i + 1)}"
                    yen.aspects."b${toString (i + 1)}"
                  ];
                }
                {
                  name = "b${toString i}";
                  value.use = [
                    yen.aspects."a${toString (i + 1)}"
                    yen.aspects."b${toString (i + 1)}"
                  ];
                }
              ]) k
            )
          )
          // {
            "a${toString k}".items = "leaf-a";
            "b${toString k}".items = "leaf-b";
          };
      }
    );

  # 100-host fan-in to root sink
  fanin =
    n:
    yen.eval (
      { yen, ... }:
      {
        yen.kinds.root = {
          spawns.host = _: yen.host;
          sinks.allHosts = {
            reduce = yen.reduce.list;
            into.out = { allHosts, ... }: { count = b.length allHosts; };
          };
        };
        yen.kinds.host = { };
        yen.host = b.listToAttrs (
          b.genList (i: {
            name = "h${toString i}";
            value = { };
          }) n
        );
        yen.aspects.reg = {
          at = yen.kinds.host;
          allHosts = { host, ... }: host.name;
        };
      }
    );

  # 120-host `targetOf` reverse-ref relational join!
  revJoin =
    n:
    yen.eval (
      {
        yen,
        ...
      }:
      {
        yen.kinds.root.spawns.host = _: yen.host;
        yen.kinds.host = {
          fields.db = yen.types.maybe yen.kinds.host;
          sinks.tags = {
            reduce = yen.reduce.set;
            into.out = { host, tags, ... }: { tags.${host.name} = tags; };
          };
        };
        yen.host = {
          db0 = { };
        }
        // b.listToAttrs (
          b.genList (i: {
            name = "app${toString i}";
            value.db = yen.host.db0;
          }) n
        );
        yen.aspects.is-db = {
          at = yen.kinds.host.targetOf yen.kinds.host.fields.db yen.kinds.host;
          tags = "db";
        };
      }
    );

  # A helper relation pairs its rows with the scope under test only for `at.self`.
  nestedAxis =
    n:
    yen.eval (
      { yen, ... }:
      {
        yen.kinds.root.spawns.host = _: yen.host;
        yen.kinds.system.fields.linux = yen.types.opt yen.types.bool true;
        yen.kinds.host.fields.system = yen.kinds.system;
        yen.system.x86 = { };
        yen.host = b.listToAttrs (
          b.genList (i: {
            name = "h${toString i}";
            value.system = yen.system.x86;
          }) n
        );
        yen.aspects.has-linux.at = yen.kinds.root.has (yen.kinds.host.where { system.linux = true; });
      }
    );

  d30 = diamond 30;
  f100 = fanin 100;
  r120 = revJoin 120;
  a320 = nestedAxis 320;
in
{
  diamond-30-ok = yes d30.ok;
  diamond-30-exact-leaves = eq d30.out.items.h0 [
    "leaf-a"
    "leaf-b"
  ];
  fanin-100-ok = yes f100.ok;
  fanin-100-count = eq f100.out.count 100;
  revjoin-120-ok = yes r120.ok;
  revjoin-120-found-db0 = eq r120.out.tags.db0 [ "db" ];
  nested-axis-320-stays-below-budget = yes a320.ok;
  nested-axis-320-matches = yes a320.active.has-linux.root;
  pay-per-use-zero-invariants-skips-cert = eq f100.check.certificate null;
}
