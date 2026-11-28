# Starlight splash homepage (`src/content/docs/index.mdx`).
{ yen, ... }:
let
  d = yen.helpers.docs;
in
{
  yen.page.index = {
    title = "yen";
    section = yen.section.project;
    target = "docs/index.md";
    route = "index";
    order = 0;
    summary = "Pure-Nix configuration language with Datalog rules and reactive sinks, with zero external dependencies.";
    frontmatter = {
      template = "splash";
      hero = {
        tagline = "${d.tupuHtml}-inspired Datalog & ${d.cyclejsHtml} reactivity for Nix.<br/>Zero external dependencies.";
        image.html = ''<img src="/yen.png" style="max-width: 80%" />'';
        actions = [
          {
            text = "Overview";
            link = "/start/overview/";
            icon = "nix";
          }
          {
            text = "Getting Started";
            link = "/start/getting-started/";
            icon = "rocket";
            variant = "minimal";
          }
          {
            text = "A Fleet on One Page";
            link = "/start/one-page-fleet/";
            icon = "puzzle";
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
      **Yen is a pure-Nix configuration framework with zero external dependencies.**
      You declare typed data, relational rules, and reactive aspects in plain Nix files.
      Yen checks your [invariants](/datalog/invariants-and-proofs/), resolves your fleet, and outputs NixOS, nix-darwin, Home Manager, or custom targets.

      <CardGrid>
      <Card title="Refs, never strings" icon="magnifier">

      Every kind, field, sink, aspect, kit, role, and enum is a typed Nix reference.
      Read [Kinds, Inheritance & Ref Enums](/model/kinds-and-extends/) and [Data Is Queried, Not Merged](/model/queried-not-merged/).

      </Card>
      <Card title='${d.tupuHtml}-inspired pure-Nix Datalog' icon="approve-check">

      Every `at` selector compiles to stratified Datalog rules alongside custom [`yen.relations`](/datalog/relations-and-rules/) and fleet-wide [`yen.invariants`](/datalog/invariants-and-proofs/).

      </Card>
      <Card title='${d.cyclejsHtml} Reactivity' icon="puzzle">

      Data flows outward through typed [sinks](/behavior/sinks-and-reducers/) and inward through read-only sources.
      Intercept requests and sinks with [`yen.cycle`](/behavior/cycle-reactivity/) and [walls](/behavior/bidirectional-composition/).

      </Card>
      <Card title="Kits & Safe Agent Staging" icon="warning">

      Package multi-host protocols as [kits & assemblies](/std/kits-and-assemblies/), then stage edits under [trust floors and grants](/migrate/agent-governance/).

      </Card>
      </CardGrid>

      ---

      ${d.note "Every page is a tested Yen example" ''
        This site, `README.md`, `CONTRIBUTING.md`, and every GitHub Actions workflow come straight from the Yen fleet in `docs/`.
        Every code block on these pages is evaluated and checked in CI before it ships.
      ''}
    '';
  };
}
