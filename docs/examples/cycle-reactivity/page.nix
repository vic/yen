# Behavior: Cycle.js reactive interception — redirect guest NixOS into containers and shift ports with `yen.cycle`.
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
  yen.page.cycle-reactivity = {
    title = "Reactive Fixpoint & Interception";
    section = yen.section.behavior;
    target = "docs/cycle-reactivity.md";
    order = 30;
    summary = "Reuse NixOS aspects inside containers with `cycle.redirect` and transform ports or tree queries with `yen.cycle`.";
    checks = {
      eval-ok = res.ok;
      guest-redirected-to-container = res.out.containers.srv.api.config.services.caddy.enable;
      host-nixos-untouched = !(res.out ? nixos);
      port-shifted = res.out.firewallPorts.srv == [ 9080 ];
    };
    body = ''
      In ${d.cyclejs}, components take read-only `sources` and return outgoing `sinks`, and middleware wraps either side cleanly.
      Yen applies that exact idea to Nix configuration.

      Write an ordinary `nixos` aspect once.
      Attach `cycle.redirect` on `yen.kinds.guest` so any `nixos` module inside a container lands under `containers.<guest>.config` on the host instead.
      You can also wrap one aspect with `cycle.isolateSink` to shift ports (for example staging `+1000`) without copying the aspect.

      ${d.file ./_files/fleet.nix "modules/fleet.nix"}

      ${d.file ./_files/middleware.nix "modules/middleware.nix"}

      Inspect the redirected container config and shifted firewall port with `nix eval`:

      ${d.sh ''
        nix eval .#containers
        nix eval .#firewallPorts
      ''}

      ${d.output "nix eval .#containers + .#firewallPorts" res.out}

      ## Querying sibling hosts via `tree.select`

      When a `cycle` aspect needs facts from other hosts (such as `knownHosts` or WireGuard peers), declare the request under `tree`.
      Then read the answer via `sources.tree.select`:

      ${d.nix ''
        cycle = { tree, ... }: {
          tree = [ { instances = yen.kinds.host; } ];
          knownHosts = map (h: h.name) (tree.select { instances = yen.kinds.host; });
        };
      ''}

      ## Practical ${d.cyclejs} middleware (`yen.cycle`)

      ${d.table
        [ "Combinator" "What config pattern it unlocks" ]
        [
          [
            "`cycle.redirect fromSink toSink fn`"
            "Reroute guest `nixos` modules into host `containers` or `microvms`"
          ]
          [
            "`cycle.isolateSink sinkRef fn`"
            "Shift ports, namespace prefixes, or inject overrides on one aspect"
          ]
          [
            "`cycle.filterSink sinkRef pred`"
            "Drop unwanted emissions from an untrusted or third-party aspect"
          ]
          [
            "`cycle.interceptTree { onRequest?; onResponse?; }`"
            "Scope a multi-tenant aspect so it only sees hosts in its own cluster"
          ]
          [
            "`cycle.wall [ SinkRef ... ]` / `cycle.onBoundary`"
            "Block OS settings from leaking out of standalone Home Manager subtrees"
          ]
          [
            "`cycle.wrap` / `cycle.compose`"
            "Build and chain your own source/sink middleware"
          ]
        ]
      }

      Next, see users and hosts talk in both directions in [Bidirectional Composition & Walls](/behavior/bidirectional-composition/).
    '';
  };
}
