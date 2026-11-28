# The Yen docs fleet schema: every page is a typed `yen.kinds.page` instance!
# Generates Starlight `.mdx` pages + `sidebar.json` (`siteFiles`) and committed repo files (`repoFiles`).
{
  yen,
  types,
  reduce,
  ...
}:
let
  b = builtins;

  starlightImports = "import { Aside, Badge, Card, CardGrid, FileTree, LinkButton, LinkCard, Steps, TabItem, Tabs } from '@astrojs/starlight/components';";

  frontmatterOf =
    page:
    "---\n${
      b.toJSON (
        {
          inherit (page) title;
          description = page.summary;
          editUrl = "https://github.com/vic/yen/blob/main/docs/examples/${page.name}/page.nix";
        }
        // page.frontmatter
      )
    }\n---";

  renderMdx =
    page:
    if page.route == "index" then
      "${frontmatterOf page}\n\n${starlightImports}\n\n${page.body}\n"
    else
      "${frontmatterOf page}\n\n${starlightImports}\n\n${page.body}\n";

  isRepoDoc = target: target == "README.md" || target == "CONTRIBUTING.md";

  allSections = {
    instances = yen.kinds.section;
  };
  allPages = {
    instances = yen.kinds.page;
  };

  sortBy = key: xs: b.sort (x: y: key x < key y) xs;

  linksIn =
    text:
    b.concatMap (
      x: if b.isList x && b.length x >= 2 && b.isString (b.elemAt x 1) then [ (b.elemAt x 1) ] else [ ]
    ) (b.split ''([]][(]|href=")(/[^)"#]*)'' text);

  uniqueList = xs: b.foldl' (acc: x: if b.elem x acc then acc else acc ++ [ x ]) [ ] xs;

  hasPrefix = pre: s: b.substring 0 (b.stringLength pre) s == pre;

  renderSidebar =
    sections: entries:
    (
      shown:
      (
        bySec:
        (
          orderedSecs:
          b.toJSON (
            map (s: {
              label = s.title;
              items = map (e: e.item) (sortBy (e: e.order) bySec.${s.name});
            }) orderedSecs
          )
          + "\n"
        )
          (sortBy (s: s.order) (b.filter (s: bySec ? ${s.name}) sections))
      )
        (b.groupBy (e: e.section.name) shown)
    )
      (b.filter (e: e.item.slug != "index") entries);

  brokenLinks =
    pages:
    (
      sitePages:
      (
        routes:
        (found: b.filter (l: !(b.elem l routes) && !(hasPrefix "/yen.png" l)) found) (
          uniqueList (b.concatMap (p: linksIn (renderMdx p)) sitePages)
        )
      )
        (map (p: if p.route == "index" then "/" else "/${p.route}/") sitePages)
    )
      (b.filter (p: !p.readmeOnly) pages);
in
{
  # Ref-typed doc sections (zero string tags!)
  yen.kinds.section.fields = {
    title = types.str;
    order = types.int;
  };

  yen.section = {
    guide = {
      title = "Guides";
      order = 1;
    };
    architecture = {
      title = "Architecture";
      order = 2;
    };
    reference = {
      title = "Reference";
      order = 3;
    };
    project = {
      title = "Project";
      order = 4;
    };
  };

  yen.kinds.page = {
    fields = {
      title = types.str;
      section = yen.kinds.section;
      target = types.str;
      order = types.opt types.int 100;
      summary = types.str;
      body = types.str;
      route = types.derive types.str (p: "${p.section.name}/${p.name}");
      frontmatter = types.opt types.attrs { };
      readmeOnly = types.opt types.bool false;
      checks = types.opt (types.attrsOf types.bool) { };
      checkCount = types.derive types.int (p: b.length (b.attrNames p.checks));
    };
    sinks = {
      markdown = {
        reduce = reduce.one;
        into = {
          out =
            { page, markdown, ... }:
            {
              pages.${page.target} = markdown;
            };
          repoFiles =
            { page, markdown, ... }:
            if isRepoDoc page.target then { ${page.target} = markdown; } else { };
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

  yen.kinds.root = {
    spawns.page = _: yen.page;
    sinks = {
      repoFiles = {
        reduce = reduce.merge;
        into.out = { repoFiles, ... }: { inherit repoFiles; };
      };
      siteFiles = {
        reduce = reduce.merge;
        into.out = { siteFiles, ... }: { inherit siteFiles; };
      };
      sidebar.reduce = reduce.list;
      assertions = {
        reduce = reduce.merge;
        into.out = { assertions, ... }: { inherit assertions; };
      };
    };
  };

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

  yen.aspects.render-site = {
    at = yen.kinds.page.where { readmeOnly = false; };
    siteFiles =
      { page, ... }:
      {
        "docs/src/content/docs/${page.route}.mdx" = renderMdx page;
      };
    sidebar =
      { page, ... }:
      {
        inherit (page) section order;
        item = {
          label = page.title;
          slug = page.route;
        };
      };
  };

  yen.aspects.build-sidebar = {
    at = yen.root;
    cycle =
      { tree, sidebar, ... }:
      {
        tree = [ allSections ];
        siteFiles."docs/src/sidebar.json" = renderSidebar (tree.select allSections) sidebar;
      };
  };

  yen.aspects.verify-links = {
    at = yen.root;
    cycle =
      { tree, ... }:
      {
        tree = [ allPages ];
        assertions."site.links-resolve" = brokenLinks (tree.select allPages) == [ ];
      };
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
