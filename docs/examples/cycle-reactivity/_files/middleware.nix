{
  yen,
  ...
}:
let
  b = builtins;
in
{
  # 1. Whole-fleet discovery: query `tree.instances yen.kinds.host` directly (no `tree = [ ... ]` echo).
  yen.aspects.export-isos = {
    at = yen.root;
    cycle =
      { tree, ... }:
      {
        out.releaseImages = b.listToAttrs (
          map (h: {
            name = "${h.name}-iso";
            value = "isoImage(${h.name})";
          }) (b.filter (h: yen.same h.form yen.form.iso) (tree.instances yen.kinds.host))
        );
      };
  };

  # 2. Reuse normal `nixos` + `firewall` features inside a guest container without editing `gitea-app`:
  #    - `redirect` moves `guest.sinks.nixos` -> `host.sinks.containers` (matched by SinkRef identity)
  #    - symmetric `isolateSink` (`sources -> val -> ...`) shifts `guest.sinks.firewall` port +10000
  yen.kinds.guest.intercept = yen.cycle.compose [
    (yen.cycle.redirect yen.kinds.guest.sinks.nixos yen.kinds.host.sinks.containers (
      { guest, ... }:
      cfg: {
        ${guest.name} = cfg;
      }
    ))
    (yen.cycle.isolateSink yen.kinds.guest.sinks.firewall (
      _: rule: rule // { tcp = map (p: p + 10000) (rule.tcp or [ ]); }
    ))
  ];
}
