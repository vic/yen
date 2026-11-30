# Behavior: Practical `cycle` patterns — whole-fleet discovery and sink middleware (`wrap`, `redirect`, `isolateSink`).
{
  yen,
  yenPkg,
  std,
  ...
}:
let
  b = builtins;
  d = yen.helpers.docs;
  res = yenPkg.eval {
    args = {
      inherit std;
    };
    modules = [
      ./_files
      (
        { yen, ... }:
        {
          yen.kinds.guest.sinks.firewall.into.out =
            { guest, firewall, ... }:
            {
              guestPorts.${guest.name} = b.concatMap (r: r.tcp or [ ]) firewall;
            };
        }
      )
    ];
  };
in
{
  yen.page.cycle-reactivity = {
    title = "Reactive Fleet Patterns & Middleware (`cycle`)";
    section = yen.section.behavior;
    target = "docs/cycle-reactivity.md";
    order = 50;
    summary = "Discover matching hosts across your fleet automatically, and redirect or transform upstream features without editing them.";
    checks = {
      eval-ok = res.ok;
      iso-auto-exported = res.out.releaseImages."installer-iso" == "isoImage(installer)";
      gitea-redirected-to-container = res.out.containers.nas.gitea.services.gitea.enable;
      guest-port-shifted = res.out.guestPorts.gitea == [ 13000 ];
    };
    body = ''
      Most features only need plain aspects (`nixos = ...; hm = ...;`).
      You reach for **`cycle`** when a feature needs one of two things plain modules cannot express cleanly:

      1. **Inspecting the fleet or reduced sinks**: for example, scanning every host with `form = yen.form.iso` to export installer images automatically, or reading `aiMcp` to render tool configs.
      2. **Wrapping upstream modules without editing them**: taking a regular `nixos` module and redirecting it into a container/MicroVM, shifting its ports for staging, or filtering out unwanted emissions.

      This pattern comes from ${d.cyclejs}: a `cycle` function reads inputs (`tree` and reduced sinks) and returns sink outputs, and Yen solves dependencies lazily in one pass.

      ${d.file ./_files/fleet.nix "modules/fleet.nix"}

      Notice two practical patterns in `middleware.nix`:
      - `export-isos` asks `tree` for every `iso` host and generates `out.releaseImages` automatically — add a new ISO host anywhere and its release package appears with zero edits to `flake.nix`.
      - `yen.kinds.guest.intercept` takes `gitea-app` (written as a normal `nixos` + `firewall` feature) and redirects its `nixos` config into `nas`'s `containers.gitea` while shifting its TCP port `3000` to `13000`.

      ${d.file ./_files/middleware.nix "modules/middleware.nix"}

      Inspect the generated release image, container config, and shifted port:

      ${d.output "nix eval .#releaseImages + .#containers + .#guestPorts" res.out}

      ## Built-in middleware helpers (`yen.cycle.*`)

      Attach middleware to any kind with `yen.kinds.<k>.intercept` (runs on every placement of that kind) or to a specific aspect with `yen.aspects.<a>.wrap`.

      ${d.table
        [ "Helper" "What it does" ]
        [
          [
            "`yen.cycle.redirect fromSink toSink fn`"
            "Moves emissions from one sink to another (e.g. `nixos` into `containers.<guest>`)"
          ]
          [
            "`yen.cycle.isolateSink sinkRef fn`"
            "Transforms every value emitted into a sink (e.g. shifting ports or prefixing paths)"
          ]
          [
            "`yen.cycle.filterSink sinkRef pred`"
            "Drops emissions that fail a predicate"
          ]
          [
            "`yen.cycle.isolateSource sinkRef fn`"
            "Transforms an incoming sink value before a `cycle` component reads it"
          ]
          [
            "`yen.cycle.wall [ sinkRefs ]`"
            "Blocks upward emissions except the listed sinks"
          ]
          [
            "`yen.cycle.compose [ m1 m2 ]`"
            "Chains multiple middlewares outer-to-inner"
          ]
        ]
      }

      Next, enforce whole-fleet rules and export portable proof certificates in [Whole-Fleet Rules & Lean 4 Proofs](/datalog/invariants-and-proofs/).
    '';
  };
}
