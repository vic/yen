# Behavior: Bidirectional composition (`sinks.<name>` feedback loop) and `wall = true` + `passUp` boundaries.
{
  yen,
  yenPkg,
  ...
}:
let
  d = yen.helpers.docs;
  res = yenPkg.eval ./_files;
in
{
  yen.page.bidirectional-composition = {
    title = "Bidirectional Composition & Walls";
    section = yen.section.behavior;
    target = "docs/bidirectional-composition.md";
    order = 40;
    summary = "Let child scopes emit requirements upward, react to reduced parent sinks downward, and isolate subtrees with `wall = true`.";
    checks = {
      eval-ok = res.ok;
      host-got-docker-only = res.out.services.dev == [ "docker" ];
      user-reacted = res.out.userConfigs.dev.vic.alias == "d=docker";
      sandbox-isolated = res.out.sandbox.jail == [ "isolated" ];
    };
    body = ''
      Most configuration tools push settings strictly top-down.
      Because Yen evaluates sinks lazily in a ${d.cyclejs} fixpoint, parents and children can talk in both directions cleanly.

      1. **Upward:** a `user` scope emits `"docker"` into its parent host's `services` sink.
      2. **Downward:** another `user` aspect reads `sinks.services` (the host's reduced value) and adds a shell alias.
      3. **Walled boundaries:** `wall = true` on `sandbox` stops stray emissions from crossing upward into the host. Only sinks listed in `passUp` (such as `out`) cross the boundary.

      ${d.file ./_files/fleet.nix "modules/fleet.nix"}

      ${d.file ./_files/aspects.nix "modules/aspects.nix"}

      Evaluating both files produces:

      ${d.value res.out}

      Notice `dev` received `"docker"` from `vic`, `vic` reacted with `"d=docker"`, and `"blocked-daemon"` from `jail` never leaked onto `dev`.
      Next, see how Yen fills aspect arguments and builds flake outputs in [Args, Partial Modules & Flake Outputs](/behavior/args-and-flake-outputs/).
    '';
  };
}
