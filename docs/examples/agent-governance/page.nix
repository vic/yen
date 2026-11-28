# Migration & Agents: `agent/` sub-flake (`stage`, `grants`, `narrow`, `floor`, `program`, `without`).
{
  yen,
  yenPkg,
  agent,
  ...
}:
let
  b = builtins;
  d = yen.helpers.docs;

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
    base = [ ./_files/base.nix ];
    change = [ ./_files/_ok-change.nix ];
    grant = webGrant;
  };

  blockedStage = agent.stage.stage {
    base = [ ./_files/base.nix ];
    change = [ ./_files/_denied-change.nix ];
    grant = webGrant;
  };

  # Structured patch program (`agent.program`) staged without hand-writing a separate file
  patchMods = agent.program.toModules [
    (agent.program.add (
      { yen, ... }:
      {
        yen.aspects.alt-https = {
          at = yen.host.web;
          ports = 8443;
        };
      }
    ))
  ];

  patchStage = agent.stage.stage {
    base = [ ./_files/base.nix ];
    change = patchMods;
    grant = webGrant;
  };
in
{
  yen.page.agent-governance = {
    title = "Agent Staging, Grants & Programs";
    section = yen.section.migrate;
    target = "docs/agent-governance.md";
    order = 30;
    summary = "Stage proposed fleet changes under ref-typed capability grants, trust floors, law-change protection, and patch programs.";
    checks = {
      allowed-passed = okStage.ok && b.elem 80 okStage.after.out.ports.web;
      denied-blocked = !blockedStage.ok && b.elem "grant-denied" blockedStage.reasons;
      patch-program-staged = patchStage.ok && b.elem 8443 patchStage.after.out.ports.web;
    };
    body = ''
      The zero-dependency `agent/` sub-flake (`github:vic/yen?dir=agent`) lets tools and agents propose fleet edits safely before any file is committed.

      ${d.file ./_files/base.nix "modules/base.nix"}

      Grant an agent permission to touch only `web`'s `ports` sink.
      Adding port `80` on `web` passes, while touching `db` is refused with `grant-denied`:

      ${d.file ./_files/_ok-change.nix "changes/ok.nix"}

      ${d.file ./_files/_denied-change.nix "changes/denied.nix"}

      Run `agent.stage.stage` in CI (for example via `nix eval --json`) to check proposed edits before merging:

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

      ## All five modules in `agent/`

      ${d.table
        [ "Module" "What it does" ]
        [
          [
            "`agent.stage.stage`"
            "Evaluates `base` vs `base ++ change`, rejecting new errors, new violations, grant breaches, trust-floor breaches, and unauthorized `law-change` edits to `invariants`, `relations`, or `labels`"
          ]
          [
            "`agent.grants.{grant,narrow}`"
            "Ref-typed scope and sink permissions with monotonic attenuation (`narrow` can only shrink)"
          ]
          [
            "`agent.floor.check`"
            "Enforces minimum trust labels across file paths (taking the minimum trust across multi-file aspects)"
          ]
          [
            "`agent.program.{add,set,retract,toModules}`"
            "Builds typed patch modules from canonical refs without string generation"
          ]
          [
            "`agent.without.{withoutAspect,withoutFile}`"
            "Runs counterfactual evaluations removing one aspect or file to measure impact"
          ]
        ]
      }

      Next, read [Errors as Data & Yen vs NixOS Modules](/reference/errors-and-principles/).
    '';
  };
}
