# The Yen docs fleet schema: every page is a typed `yen.kinds.page` instance!
{
  yen,
  types,
  reduce,
  ...
}:
let
  b = builtins;
in
{
  # Ref-typed doc sections (zero string tags!)
  yen.kinds.section = { };
  yen.section.project = { };
  yen.section.guide = { };
  yen.section.architecture = { };
  yen.section.reference = { };

  yen.kinds.page = {
    fields = {
      title = types.str;
      section = yen.kinds.section;
      target = types.str;
      order = types.opt types.int 100;
      summary = types.str;
      body = types.str;
      checks = types.opt (types.attrsOf types.bool) { };
      checkCount = types.derive types.int (p: b.length (b.attrNames p.checks));
    };
    sinks = {
      markdown = {
        reduce = reduce.one;
        into.out =
          { page, markdown, ... }:
          {
            pages.${page.target} = markdown;
          };
      };
      assertions = {
        reduce = reduce.merge;
        into.out =
          { assertions, ... }:
          {
            inherit assertions;
          };
      };
    };
  };

  yen.kinds.root.spawns.page = _: yen.page;

  yen.aspects.render-page = {
    at = yen.kinds.page;
    markdown =
      { page, ... }:
      if page.section == yen.section.project then
        page.body
      else
        ''
          # ${page.title}

          > ${page.summary}

          ${page.body}
        '';
  };

  yen.aspects.collect-checks = {
    at = yen.kinds.page;
    assertions =
      { page, ... }:
      b.listToAttrs (
        map (k: {
          name = "${page.name}.${k}";
          value = page.checks.${k};
        }) (b.attrNames page.checks)
      );
  };

  # Pure-Nix Datalog invariants over the docs fleet itself!
  yen.invariants.every-page-has-summary =
    { P }:
    {
      bad = P;
      pos = [
        (yen.facts.kind yen.kinds.page P)
        (yen.facts.page.summary P "")
      ];
    };

  yen.invariants.every-guide-has-checks =
    { P }:
    {
      bad = P;
      pos = [
        (yen.facts.page.section P yen.section.guide)
        (yen.facts.page.checkCount P 0)
      ];
    };
}
