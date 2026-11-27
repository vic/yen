# Guide: Sinks, reducers, kind `wall` boundaries, and `raw`/`lit`/`many`/`emit`.
{
  yen,
  yenPkg,
  ...
}:
let
  res = yenPkg.eval (
    {
      yen,
      types,
      reduce,
      ...
    }:
    {
      yen.kinds.host = {
        spawns.sandbox = _: yen.sandbox;
        sinks = {
          osPorts = {
            reduce = reduce.set;
            into.out =
              { host, osPorts, ... }:
              {
                osPorts.${host.name} = osPorts;
              };
          };
          overlays = {
            raw = true;
            reduce = reduce.list;
            into.out =
              { host, overlays, ... }:
              {
                overlayCount.${host.name} = builtins.length overlays;
              };
          };
        };
      };

      # `wall = true` blocks upward emissions except sinks listed in `passUp`!
      yen.kinds.sandbox = {
        wall = true;
        passUp = [ yen.kinds.root.sinks.out ];
        sinks.local = {
          reduce = reduce.set;
          into.out =
            { sandbox, local, ... }:
            {
              local.${sandbox.name} = local;
            };
        };
      };

      yen.kinds.root.spawns.host = _: yen.host;
      yen.host.node1 = { };
      yen.sandbox.jail = { };

      yen.aspects.host-base = {
        at = yen.kinds.host;
        osPorts = yen.lib.many [
          22
          443
        ];
        # `raw = true` passes functions verbatim without Yen arg-filling!
        overlays = final: prev: { };
      };

      yen.aspects.sandbox-attempt = {
        at = yen.kinds.sandbox;
        osPorts = 9999; # Blocked at the sandbox wall!
        local = "ok";
      };
    }
  );
in
{
  yen.page.sinks-and-walls = {
    title = "Sinks, Reducers, and Kind Walls";
    section = yen.section.guide;
    target = "docs/sinks-and-walls.md";
    order = 80;
    summary = "Isolate subtrees with `wall = true`, emit multi-elements with `many`, and preserve raw functions with `raw = true`.";
    checks = {
      eval-ok = res.ok;
      wall-blocked-9999 =
        res.out.osPorts.node1 == [
          22
          443
        ];
      sandbox-kept-local = res.out.local.jail == [ "ok" ];
      raw-overlay-preserved = res.out.overlayCount.node1 == 1;
    };
    body = ''
      ## Kind walls (`wall = true` + `passUp`)

      Setting `wall = true` on a kind installs a Cycle.js boundary interceptor that prevents any aspect active inside that subtree from leaking emissions upward into parent sinks, except those explicitly listed in `passUp` (as `SinkRef`s).

      ## Emission helpers

      - `yen.lib.many [ a b ]` emits multiple distinct elements into a sink.
      - `yen.lib.lit fn` or `raw = true` on a sink preserves functions verbatim (ideal for `nixpkgs.overlays` and NixOS modules).
      - `yen.lib.emit SinkRef value` emits dynamically to a sink by reference.
    '';
  };
}
