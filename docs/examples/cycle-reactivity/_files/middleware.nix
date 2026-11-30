{
  yen,
  ...
}:
let
  b = builtins;
  allHosts = {
    instances = yen.kinds.host;
  };
in
{
  # 1. Whole-fleet discovery: automatically export an ISO package for every `form = iso` host.
  yen.aspects.export-isos = {
    at = yen.root;
    cycle =
      { tree, ... }:
      {
        tree = [ allHosts ];
        out.releaseImages = b.listToAttrs (
          map (h: {
            name = "${h.name}-iso";
            value = "isoImage(${h.name})";
          }) (b.filter (h: yen.same h.form yen.form.iso) (tree.select allHosts))
        );
      };
  };

  # 2. Reuse a normal `nixos` aspect inside a guest container without editing `gitea-app`:
  #    redirect `guest.nixos` -> `host.containers.<guest>` and shift container ports by +10000.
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
