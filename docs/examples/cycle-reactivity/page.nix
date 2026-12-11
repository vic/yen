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
          yen.kinds.host.sinks.notes = {
            reduce = yen.reduce.list;
            into.out = { host, notes, ... }: if notes == [ ] then { } else { notes.${host.name} = notes; };
          };
          # `yen.emit` is unpacked before `mw.after`, so `isolateSink` / `filterSink` transform it uniformly.
          yen.aspects.dynamic-notes = {
            at = yen.host.nas;
            emit = [
              (yen.emit yen.kinds.host.sinks.notes {
                text = "keep";
                keep = true;
              })
              (yen.emit yen.kinds.host.sinks.notes {
                text = "drop";
                keep = false;
              })
            ];
            wrap = [
              (yen.cycle.isolateSink yen.kinds.host.sinks.notes (_: n: "note:${n.text}"))
              (yen.cycle.filterSink yen.kinds.host.sinks.notes (_: n: n.keep))
            ];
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
      emit-unpacked-before-after = res.out.notes.nas == [ "note:keep" ];
    };
    body = ''
      Most features only need plain aspects (`nixos = ...; hm = ...;`).
      You reach for **`cycle`** when a feature needs one of two things plain modules cannot express cleanly:

      1. **Inspecting the fleet or reduced sinks**: for example, scanning `tree.instances yen.kinds.host` directly (no `tree = [ ... ]` echo boilerplate needed) for every `form = yen.form.iso` host to export installer images automatically.
      2. **Wrapping upstream modules without editing them**: taking a regular `nixos` module and redirecting it into a container/MicroVM, shifting its ports for staging, or filtering out unwanted emissions.

      This pattern comes from ${d.cyclejs}: a `cycle` function reads inputs (`tree` and reduced sinks) and returns sink outputs, and Yen solves dependencies lazily in one pass.

      ${d.file ./_files/fleet.nix "modules/fleet.nix"}

      Notice two practical patterns in `middleware.nix`:
      - `export-isos` reads `tree.instances yen.kinds.host` directly and generates `out.releaseImages` automatically — add a new ISO host anywhere and its release package appears with zero edits to `flake.nix`.
      - `yen.kinds.guest.intercept` takes `gitea-app` (written as a normal `nixos` + `firewall` feature) and redirects its `nixos` config into `nas`'s `containers.gitea` while shifting its TCP port `3000` to `13000`.

      ${d.file ./_files/middleware.nix "modules/middleware.nix"}

      Inspect the generated release image, container config, and shifted port:

      ${d.output "nix eval .#releaseImages + .#containers + .#guestPorts" {
        inherit (res.out) releaseImages containers guestPorts;
      }}

      ## Built-in middleware helpers (`yen.cycle.*`)

      Attach middleware to a specific aspect with `yen.aspects.<a>.wrap` (transforms its own outputs, including `yen.emit` which is unpacked before `mw.after`) or to any kind with `yen.kinds.<k>.intercept` (intercepts emissions at or inside that kind as well as upward boundary crossings, plus `interceptTree` and `isolateSource` for components inside it).
      Every combinator matches sinks by **`SinkRef` identity** (never raw string names) and uses the symmetric `(sources -> val -> ...)` signature for both `wrap` and `intercept`.

      ${d.table
        [ "Helper" "What it does" ]
        [
          [
            "`yen.cycle.redirect fromSink toSink (sources: val: ...)`"
            "Moves emissions from one `SinkRef` to another (e.g. `guest.sinks.nixos` into `host.sinks.containers`)"
          ]
          [
            "`yen.cycle.isolateSink sinkRef (sources: val: ...)`"
            "Transforms every value emitted into a `SinkRef` (symmetric in `wrap` and `intercept`)"
          ]
          [
            "`yen.cycle.filterSink sinkRef (sources: val: bool)`"
            "Drops emissions that fail a predicate (symmetric in `wrap` and `intercept`)"
          ]
          [
            "`yen.cycle.isolateSource sinkRef fn`"
            "Transforms an incoming sink value before a `cycle` component reads it"
          ]
          [
            "`yen.cycle.block [ sinkRefs ]`"
            "Kind-boundary interceptor blocking listed `SinkRef`s (and sub-kinds) from crossing upward while keeping other sinks open"
          ]
          [
            "`yen.cycle.wall [ sinkRefs ]`"
            "Kind-boundary interceptor blocking all upward emissions except the listed `SinkRef`s"
          ]
          [
            "`yen.cycle.onBoundary (ctx: elem: elem | null)`"
            "Custom upward kind-boundary interceptor with provenance access"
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
