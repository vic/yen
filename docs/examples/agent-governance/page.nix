# Adoption: Safe AI and CI automation with `agent/` (`stage`, `grants`, `floor`, `program`, `without`).
{
  yen,
  yenPkg,
  std,
  agent,
  ...
}:
let
  b = builtins;
  d = yen.helpers.docs;
  evalArgs = {
    inherit std agent;
  };
  baseRes = yenPkg.eval {
    args = evalArgs;
    modules = [ ./_files/base.nix ];
  };
  webGrant = baseRes.out.webGrant;

  okStage = agent.stage.stage {
    args = evalArgs;
    base = [ ./_files/base.nix ];
    change = [ ./_files/_ok-change.nix ];
    grant = webGrant;
  };

  blockedStage = agent.stage.stage {
    args = evalArgs;
    base = [ ./_files/base.nix ];
    change = [ ./_files/_denied-change.nix ];
    grant = webGrant;
  };

  # Structured patch program (`agent.program`) staged without creating a temporary file.
  patchMods = agent.program.toModules [
    (agent.program.add (
      { yen, ... }:
      {
        yen.aspects.alt-https = {
          at = yen.host.web;
          firewall.tcp = [ 8443 ];
        };
      }
    ))
  ];

  patchStage = agent.stage.stage {
    args = evalArgs;
    base = [ ./_files/base.nix ];
    change = patchMods;
    grant = webGrant;
  };
in
{
  yen.page.agent-governance = {
    title = "Safe AI & CI Edits (`agent/`)";
    section = yen.section.migrate;
    target = "docs/agent-governance.md";
    order = 30;
    summary = "Dry-run agent or CI changes under checked host/sink permissions, trust floors, and law-change protection before touching your repo.";
    checks = {
      allowed-passed = okStage.ok && b.elem 80 okStage.after.out.ports.web;
      denied-blocked = !blockedStage.ok && b.elem "grant-denied" blockedStage.reasons;
      patch-program-staged = patchStage.ok && b.elem 8443 patchStage.after.out.ports.web;
    };
    body = ''
      Letting an AI coding agent or CI bot edit your NixOS fleet is risky if a small web tweak accidentally opens a database port or weakens one of your fleet invariants.

      The zero-dependency `agent/` sub-flake (`github:vic/yen?dir=agent`) dry-runs any proposed change against your base fleet in pure Nix and checks whether it stays inside an explicit permission boundary.

      ## 1. Define a permission grant with real refs

      Notice `webGrant` uses checked references (`yen.host.web` and the machine ${d.std.sinks.machine.firewall} sink).
      By default `allowLaws = false`, so an agent can never silently weaken or delete a `yen.invariants` rule either.

      ${d.file ./_files/base.nix "modules/base.nix"}

      ## 2. Stage an allowed edit vs a forbidden edit

      Adding port `80` on `web` stays inside `webGrant` and passes:

      ${d.file ./_files/_ok-change.nix "changes/ok.nix"}

      Opening port `9000` on `db` touches a host outside `webGrant` and is blocked with `grant-denied`:

      ${d.file ./_files/_denied-change.nix "changes/denied.nix"}

      Stage any proposed change in CI or from an MCP server with `agent.stage.stage`:

      ${d.nix ''
        verdict = agent.stage.stage {
          base = [ ./modules ];
          change = [ ./changes/proposed.nix ];
          grant = webGrant;
        };
      ''}

      ${d.output "agent.stage.stage verdicts" {
        okChange = {
          inherit (okStage) ok reasons;
          webPorts = okStage.after.out.ports.web;
        };
        deniedChange = {
          inherit (blockedStage) ok reasons;
        };
        patchProgramWebPorts = patchStage.after.out.ports.web;
      }}

      ## All five safety tools in `agent/`

      ${d.table
        [ "Module" "What it protects" ]
        [
          [
            "`agent.stage.stage`"
            "Dry-runs `change` on top of `base`, returning `{ ok; reasons; diff; newViolations; lean; }` with zero disk writes"
          ]
          [
            "`agent.grants.grant` / `narrow`"
            "Restricts edits to specific hosts/sinks; `narrow g1 g2` only shrinks permissions for sub-agents"
          ]
          [
            "`agent.floor.check`"
            "Trust floor: blocks any change that touches a host with `trusted = true` or lowers trust"
          ]
          [
            "`agent.program`"
            "Builds validated patch modules (`add`, `drop`, `setField`, `use`) directly in Nix without writing temp files"
          ]
          [
            "`agent.without`"
            "Counterfactual check: 'what breaks if we remove this host or aspect?'"
          ]
        ]
      }

      Next, see how Yen reports structured errors and compares side-by-side with NixOS modules in [Errors as Data & Yen vs NixOS Modules](/reference/errors-and-principles/).
    '';
  };
}
