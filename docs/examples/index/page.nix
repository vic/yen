# Starlight splash homepage (`src/content/docs/index.mdx`).
{ yen, ... }:
{
  yen.page.index = {
    title = "yen";
    section = yen.section.project;
    target = "docs/index.md";
    route = "index";
    order = 0;
    summary = "Pure-Nix reactive Datalog and Cycle.js configuration framework with zero dependencies.";
    frontmatter = {
      template = "splash";
      hero = {
        tagline = "Pure-Nix reactive Datalog & Cycle.js configurations\nwith zero external dependencies.";
        image.html = ''<img src="/yen.png" style="max-width: 80%" />'';
        actions = [
          {
            text = "Getting Started";
            link = "/guide/getting-started/";
            icon = "rocket";
          }
          {
            text = "Cycle Reactivity";
            link = "/guide/cycle-reactivity/";
            icon = "puzzle";
            variant = "minimal";
          }
          {
            text = "API Reference";
            link = "/reference/api-reference/";
            icon = "open-book";
            variant = "minimal";
          }
          {
            text = "Source code";
            link = "https://github.com/vic/yen";
            icon = "github";
            variant = "minimal";
          }
        ];
      };
    };
    checks = {
      is-splash = true;
    };
    body = ''
      **Yen is a pure-Nix reactive configuration framework with zero external dependencies.**
      You declare typed data, relational Datalog rules, and reactive `sources -> sinks` aspects in plain Nix — and Yen checks your [invariants](/guide/invariants-datalog/), resolves your fleet, and builds NixOS, nix-darwin, Home Manager, and non-NixOS targets.

      <CardGrid>
      <Card title="Refs, never strings" icon="magnifier">

      Every kind, field, sink, aspect, kit, role, and enum is a first-class Nix reference. See [Kinds & Extends](/guide/kinds-and-extends/) and [Selectors (`at`)](/guide/selectors-at/).

      </Card>
      <Card title="[Tupu](https://github.com/vic/tupu) inspired pure-Nix Datalog" icon="approve-check">

      Every `at` selector compiles directly to stratified semi-naive Datalog rules alongside custom [`yen.relations`](/guide/datalog-and-relations/) and fleet-wide [`yen.invariants`](/guide/invariants-datalog/).

      </Card>
      <Card title="[Cycle.js](https://cycle.js.org) Reactivity" icon="puzzle">

      Data flows outward via typed [sinks and walls](/guide/sinks-and-walls/) and inward via read-only sources, with full [`yen.cycle`](/guide/cycle-reactivity/) interception and [bidirectional composition](/guide/bidirectional-composition/).

      </Card>
      <Card title="Kits & Safe Agent Staging" icon="warning">

      Compose isolated [kits & assemblies](/guide/kits-and-assemblies/), stage changes with trust floors and capability grants ([Agent Staging](/guide/agent-staging/)), and fail closed on every error.

      </Card>
      </CardGrid>

      ---

      :::note[Every page is a tested Yen instance]
      This documentation site, `README.md`, `CONTRIBUTING.md`, and every GitHub Actions workflow are generated directly by the Yen fleet in `docs/` — every code example is evaluated and verified in CI.
      :::
    '';
  };
}
