# Guide: Agent governance (`agent` sub-flake: `stage`, `grants`, `floor`, `program`, `without`).
{
  yen,
  yenPkg,
  agent,
  ...
}:
let
  b = builtins;

  baseMod =
    {
      yen,
      types,
      reduce,
      ...
    }:
    {
      yen.kinds.host = {
        fields.port = types.port;
        sinks.ports = {
          reduce = reduce.set;
          into.out =
            { host, ports, ... }:
            {
              ports.${host.name} = ports;
            };
        };
      };
      yen.kinds.root.spawns.host = _: yen.host;
      yen.host.web.port = 443;
      yen.host.db.port = 5432;
      yen.aspects.base = {
        at = yen.host.web;
        ports = 443;
      };
    };

  allowedChange =
    { yen, ... }:
    {
      yen.aspects.http = {
        at = yen.host.web;
        ports = 80;
      };
    };

  deniedChange =
    { yen, ... }:
    {
      yen.aspects.db-leak = {
        at = yen.host.db;
        ports = 5432;
      };
    };

  webGrant = agent.grants.grant {
    scopes = [
      {
        __inst = {
          kind = [ "host" ];
          name = "web";
        };
      }
    ];
    sinks = [
      {
        __sink = {
          kind = [ "host" ];
          name = "ports";
        };
      }
    ];
  };

  okStage = agent.stage.stage {
    base = [ baseMod ];
    change = [ allowedChange ];
    grant = webGrant;
  };

  blockedStage = agent.stage.stage {
    base = [ baseMod ];
    change = [ deniedChange ];
    grant = webGrant;
  };
in
{
  yen.page.agent-staging = {
    title = "Agent Governance & Safe Staging";
    section = yen.section.guide;
    target = "docs/agent-staging.md";
    order = 140;
    summary = "Stage proposed changes under ref-typed capability grants, trust floors, and law-change protection.";
    checks = {
      allowed-change-passed = okStage.ok && b.elem 80 okStage.after.out.ports.web;
      out-of-scope-denied = !blockedStage.ok && b.elem "grant-denied" blockedStage.reasons;
    };
    body = ''
      The `agent/` sub-flake (`github:vic/yen?dir=agent`, zero external inputs) governs automated fleet edits:

      - **`agent.stage.stage`**: evaluates `base` vs `base ++ change` with full `args` context, blocking unauthorized `law-change` edits to `invariants`, `relations`, or `labels`.
      - **`agent.grants.grant` & `narrow`**: ref-typed scope and sink permissions with monotonic attenuation.
      - **`agent.floor.check`**: enforces trust floors over structured `edge.aspect` keys (meeting trust across multi-file aspects).
      - **`agent.program.{add,set,retract,toModules}`**: structured patch programs over canonical refs.
      - **`agent.without.{withoutAspect,withoutFile}`**: counterfactual impact analysis.
    '';
  };
}
