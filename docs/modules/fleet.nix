# The Yen docs fleet schema: every page is a typed `yen.kinds.page` instance!
# Generates Starlight `.mdx` pages + `sidebar.json` (`siteFiles`) and committed repo files (`repoFiles`).
{
  yen,
  yenPkg,
  std,
  rootDir,
  ...
}:
let
  b = builtins;

  starlightImports = "import { Aside, Badge, Card, CardGrid, FileTree, LinkButton, LinkCard, Steps, TabItem, Tabs } from '@astrojs/starlight/components';";

  indexImports = b.concatStringsSep "\n" [
    starlightImports
    "import Features from '../../components/Features.astro';"
    "import Feature from '../../components/Feature.astro';"
    "import Ladder from '../../components/Ladder.astro';"
    "import Rung from '../../components/Rung.astro';"
    "import Explore from '../../components/Explore.astro';"
    "import GetInvolved from '../../components/GetInvolved.astro';"
    "import Sponsors from '../../components/Sponsors.astro';"
    "import Faq from '../../components/Faq.astro';"
  ];

  spaces = n: b.concatStringsSep "" (b.genList (_: " ") n);

  dropTrailingNewline =
    s:
    (n: if n > 0 && b.substring (n - 1) 1 s == "\n" then b.substring 0 (n - 1) s else s) (
      b.stringLength s
    );

  isIdent = s: b.match "[A-Za-z_][A-Za-z0-9_'-]*" s != null;

  prettyNix =
    ind: v:
    if v == null then
      "null"
    else if b.isBool v then
      if v then "true" else "false"
    else if b.isInt v || b.isFloat v then
      toString v
    else if b.isString v then
      b.toJSON v
    else if b.isList v then
      if v == [ ] then
        "[ ]"
      else if b.all (x: b.isString x || b.isInt x || b.isBool x) v && b.length v <= 4 then
        "[ ${b.concatStringsSep " " (map (prettyNix ind) v)} ]"
      else
        "[\n${
          b.concatStringsSep "\n" (map (x: "${spaces (ind + 2)}${prettyNix (ind + 2) x}") v)
        }\n${spaces ind}]"
    else if b.isAttrs v then
      if v == { } then
        "{ }"
      else
        "{\n${
          b.concatStringsSep "\n" (
            map (
              k: "${spaces (ind + 2)}${if isIdent k then k else b.toJSON k} = ${prettyNix (ind + 2) v.${k}};"
            ) (b.attrNames v)
          )
        }\n${spaces ind}}"
    else
      b.toJSON (toString v);

  fence =
    lang: meta: text:
    "```${lang}${if meta == "" then "" else " ${meta}"}\n${dropTrailingNewline text}\n```";

  isPlainAttrs = v: b.isAttrs v && !(v ? __functor) && !(v ? type && v.type == "derivation");

  deepMerge =
    lhs: rhs:
    if isPlainAttrs lhs && isPlainAttrs rhs then
      lhs // b.mapAttrs (k: v: if lhs ? ${k} then deepMerge lhs.${k} v else v) rhs
    else if b.isList lhs && b.isList rhs then
      lhs ++ rhs
    else
      rhs;

  dedupModKeys =
    mods:
    map (x: x.m) (
      b.genericClosure {
        startSet = b.genList (
          i:
          (m: {
            key = if b.isAttrs m && m ? key then "k:${toString m.key}" else "i:${toString i}";
            inherit m;
          })
            (b.elemAt mods i)
        ) (b.length mods);
        operator = _: [ ];
      }
    );

  stubModArgs = {
    lib = {
      mkDefault = x: x;
      mkForce = x: x;
      mkIf = cond: body: if cond then body else { };
    };
    pkgs = {
      git = "pkgs.git";
      neovim = "pkgs.neovim";
      curl = "pkgs.curl";
      ripgrep = "pkgs.ripgrep";
      docker = "pkgs.docker";
      vscode = "pkgs.vscode";
    };
    config = { };
  };

  evalMod =
    m:
    if b.isFunction m || (b.isAttrs m && m ? __functor) then
      evalMod (m stubModArgs)
    else if b.isAttrs m && m ? imports then
      b.foldl' deepMerge (b.mapAttrs (_: v: if isPlainAttrs v then evalMod v else v) (
        b.removeAttrs m [
          "imports"
          "key"
        ]
      )) (map evalMod (dedupModKeys m.imports))
    else if isPlainAttrs m then
      b.mapAttrs (_: v: if isPlainAttrs v then evalMod v else v) m
    else
      { };

  mergeModules = mods: b.foldl' deepMerge { } (map evalMod (dedupModKeys mods));

  stdOut =
    { yen, ... }:
    {
      yen.kinds.host.sinks.nixos.into.out =
        { host, nixos, ... }:
        if nixos == [ ] then { } else { nixos.${host.name} = mergeModules nixos; };
      yen.kinds.mac.sinks.darwin.into.out =
        { mac, darwin, ... }:
        if darwin == [ ] then { } else { darwin.${mac.name} = mergeModules darwin; };
      yen.kinds.user.sinks.hm.into.out =
        {
          machine,
          user,
          hm,
          ...
        }:
        if hm == [ ] then { } else { hm.${machine.name}.${user.name} = mergeModules hm; };
      yen.kinds.home.sinks.hm.into.out =
        { home, hm, ... }:
        {
          home.${home.name} = mergeModules hm;
        };
    };

  # Source links for std entries. A kit or a file module links to its file. Any other entry links
  # to the line that binds it: a re-export (`inherit nixos ...;`) continues at the top-level
  # `  nixos =` of the same file. `site.std-links-hit-definitions` checks every line.
  splitLines = s: b.filter b.isString (b.split "\n" s);
  relPath = p: b.substring (b.stringLength (toString rootDir) + 1) (-1) (toString p);
  numbered = fileLines: b.genList (n: n + 1) (b.length fileLines);
  bindsAt =
    indent: name: fileLines: n:
    b.match "${indent}([A-Za-z_.]+\\.)?${name} =.*" (b.elemAt fileLines (n - 1)) != null;
  # Lazy per-file line cache for std files so each file is read and split at most once.
  stdFileLines = b.listToAttrs (
    map (p: {
      name = toString p;
      value = splitLines (b.readFile p);
    }) ([ (rootDir + "/std/default.nix") ] ++ stdFiles)
  );
  linesOfFile = file: stdFileLines.${toString file} or (splitLines (b.readFile file));
  defLine =
    name: pos:
    (
      fileLines:
      if bindsAt "[[:space:]]*" name fileLines pos.line then
        pos.line
      else
        b.head (b.filter (bindsAt "  " name fileLines) (numbered fileLines) ++ [ pos.line ])
    )
      (linesOfFile pos.file);
  stdDef =
    group: name: value:
    if b.isPath value then
      { file = relPath value; }
    else
      (pos: {
        file = relPath pos.file;
        line = defLine name pos;
        inherit name;
      })
        (b.unsafeGetAttrPos name std.${group});
  # The `yen.kinds` a std file writes. Its arguments are never forced: positions only.
  fileKinds =
    file:
    ((f: f (b.mapAttrs (_: _: null) (b.functionArgs f))) (yenPkg.loader.self._meta.importFile file))
    .yen.kinds or { };
  stdFiles = b.filter b.isPath (b.attrValues std.modules ++ b.attrValues std.kits);
  # A kind is declared where a line binds it (`yen.kinds.user = {`), not where a sink is added.
  kindDefs =
    file:
    (
      kinds: fileRel: fileLines:
      b.filter
        (
          d:
          bindsAt "[[:space:]]*" d.name (
            if d.file == fileRel then fileLines else splitLines (b.readFile (rootDir + "/${d.file}"))
          ) d.line
        )
        (
          map (
            k:
            (pos: {
              file = relPath pos.file;
              line = pos.line;
              name = k;
            })
              (b.unsafeGetAttrPos k kinds)
          ) (b.attrNames kinds)
        )
    )
      (fileKinds file)
      (relPath file)
      (splitLines (b.readFile file));
  # Every sink a std module or kit file declares, read from its attribute position.
  sinkDefs =
    file:
    (
      kinds:
      b.concatMap (
        k:
        map (s: {
          kind = k;
          sink = s;
          def =
            (pos: {
              file = relPath pos.file;
              line = pos.line;
              name = s;
            })
              (b.unsafeGetAttrPos s kinds.${k}.sinks);
        }) (b.attrNames (kinds.${k}.sinks or { }))
      ) (b.attrNames kinds)
    )
      (fileKinds file);
  stdDefs = {
    kinds = b.listToAttrs (
      map (d: {
        name = d.name;
        value = d;
      }) (b.concatMap kindDefs stdFiles)
    );
    kits = b.mapAttrs (stdDef "kits") std.kits;
    modules = b.mapAttrs (stdDef "modules") std.modules;
    lib = b.mapAttrs (stdDef "lib") std.lib;
    sinks = b.foldl' (
      acc: d:
      acc
      // {
        ${d.kind} = (acc.${d.kind} or { }) // {
          ${d.sink} = d.def;
        };
      }
    ) { } (b.concatMap sinkDefs stdFiles);
  };
  defUrl =
    def:
    if def ? line then
      docsHelper.srcLine def.file def.line
    else
      "https://github.com/vic/yen/blob/main/${def.file}";
  stdLinks = {
    kinds = b.mapAttrs (n: def: "[`yen.kinds.${n}`](${defUrl def})") stdDefs.kinds;
    kits = b.mapAttrs (n: def: "[`std.kits.${n}`](${defUrl def})") stdDefs.kits;
    modules = b.mapAttrs (n: def: "[`std.modules.${n}`](${defUrl def})") stdDefs.modules;
    lib = b.mapAttrs (n: def: "[`std.lib.${n}`](${defUrl def})") stdDefs.lib;
    sinks = b.mapAttrs (_: b.mapAttrs (s: def: "[`${s}`](${defUrl def})")) stdDefs.sinks;
  };
  allStdLinks =
    b.concatMap b.attrValues [
      stdLinks.kits
      stdLinks.modules
      stdLinks.lib
    ]
    ++ b.concatMap b.attrValues (b.attrValues stdLinks.sinks);
  stdSinkNames = b.concatMap (
    k: map (s: "yen.kinds.${k}.sinks.${s}") (b.attrNames stdDefs.sinks.${k})
  ) (b.attrNames stdDefs.sinks);
  stdSinkBlanks = map (_: "") stdSinkNames;
  allStdLinkBlanks = map (_: "") allStdLinks;
  # Prose (fences removed, linked std entries removed) that still names a std entry.
  hasBareStd =
    text:
    (
      prose:
      b.match ".*std\\.(kits|modules|lib)\\.[A-Za-z].*" prose != null
      || b.replaceStrings stdSinkNames stdSinkBlanks prose != prose
    )
      (b.replaceStrings allStdLinks allStdLinkBlanks (stripFences text));
  unlinkedStdPages = pages: map (p: p.name) (b.filter (p: hasBareStd p.body) pages);
  # Every std def with a line must point at a line that binds its name.
  missedStdDefs =
    b.filter
      (
        def:
        def ? line && !(bindsAt "[[:space:]]*" def.name (linesOfFile (rootDir + "/${def.file}")) def.line)
      )
      (
        b.concatMap b.attrValues [
          stdDefs.kits
          stdDefs.modules
          stdDefs.lib
        ]
        ++ b.concatMap b.attrValues (b.attrValues stdDefs.sinks)
      );

  docsHelper = {
    inherit mergeModules stdOut;
    # Markdown source links: `std.kits.<name>`, `std.modules.<name>`, `std.lib.<name>`,
    # and `sinks.<kind>.<sink>` (link text: the sink name) for every sink a std file declares.
    std = stdLinks;
    # Definition sites (`{ file; line?; name?; }`) behind `std`, plus `kinds` a std file declares.
    inherit stdDefs;
    stdUrl = defUrl;
    tupu = "[Tupu](https://github.com/vic/tupu)";
    cyclejs = "[Cycle.js](https://cycle.js.org)";
    tupuHtml = ''<a href="https://github.com/vic/tupu">Tupu</a>'';
    cyclejsHtml = ''<a href="https://cycle.js.org">Cycle.js</a>'';
    # GitHub URL of a repository path (relative, no leading slash), e.g. `templates/fleet/`
    src = rel: "https://github.com/vic/yen/tree/main/${rel}";
    # GitHub URL of one line of a repository file
    srcLine = rel: line: "https://github.com/vic/yen/blob/main/${rel}#L${toString line}";
    file = path: title: fence "nix" ''title="${title}"'' (b.readFile path);
    fileLang =
      lang: path: title:
      fence lang ''title="${title}"'' (b.readFile path);
    code = lang: text: fence lang "" text;
    nix = text: fence "nix" "" text;
    sh = text: fence "sh" ''frame="terminal"'' text;
    output = title: val: fence "nix" ''title="${title}"'' (prettyNix 0 val);
    value = val: fence "nix" ''title="result"'' (prettyNix 0 val);
    note = title: body: ":::note[${title}]\n${dropTrailingNewline body}\n:::";
    tip = title: body: ":::tip[${title}]\n${dropTrailingNewline body}\n:::";
    caution = title: body: ":::caution[${title}]\n${dropTrailingNewline body}\n:::";
    table =
      headers: rows:
      b.concatStringsSep "\n" (
        [
          "| ${b.concatStringsSep " | " headers} |"
          "| ${b.concatStringsSep " | " (map (_: "---") headers)} |"
        ]
        ++ map (r: "| ${b.concatStringsSep " | " r} |") rows
      );
  };

  plainText = s: b.replaceStrings [ "`" ] [ "" ] s;

  frontmatterOf =
    page:
    "---\n${
      b.toJSON (
        {
          title = plainText page.title;
          description = plainText page.summary;
          editUrl = "https://github.com/vic/yen/blob/main/docs/examples/${page.name}/page.nix";
        }
        // page.frontmatter
      )
    }\n---";

  renderMdx =
    page:
    "${frontmatterOf page}\n\n${
      if page.route == "index" then indexImports else starlightImports
    }\n\n${page.body}\n";

  isRepoDoc = target: target == "README.md" || target == "CONTRIBUTING.md";

  sortBy = key: xs: b.sort (x: y: key x < key y) xs;

  linksIn =
    text:
    b.concatMap (
      x: if b.isList x && b.length x >= 2 && b.isString (b.elemAt x 1) then [ (b.elemAt x 1) ] else [ ]
    ) (b.split ''([]][(]|href=")(/[^)"#]*)'' text);

  uniqueList =
    xs:
    b.attrNames (
      b.listToAttrs (
        map (name: {
          inherit name;
          value = null;
        }) xs
      )
    );

  hasPrefix = pre: s: b.substring 0 (b.stringLength pre) s == pre;

  # Strip fenced ```...``` blocks and inline `...` code spans for prose checks.
  stripFences =
    text:
    (
      parts:
      b.concatStringsSep "\n" (
        b.genList (i: if i / 2 * 2 == i then b.elemAt parts i else "") (b.length parts)
      )
    )
      (b.filter b.isString (b.split "```" text));

  stripTicks =
    text:
    (
      parts:
      b.concatStringsSep " " (
        b.genList (i: if i / 2 * 2 == i then b.elemAt parts i else "") (b.length parts)
      )
    )
      (b.filter b.isString (b.split "`" text));

  stripLinkedBrand =
    text:
    b.replaceStrings
      [
        "[Tupu](https://github.com/vic/tupu)"
        "[tupu](https://github.com/vic/tupu)"
        ''<a href="https://github.com/vic/tupu">Tupu</a>''
        "[Cycle.js](https://cycle.js.org)"
        "[cycle.js](https://cycle.js.org)"
        ''<a href="https://cycle.js.org">Cycle.js</a>''
        "https://github.com/vic/tupu"
        "https://cycle.js.org"
      ]
      [
        ""
        ""
        ""
        ""
        ""
        ""
        ""
        ""
      ]
      text;

  hasBareBrand =
    text:
    (prose: b.match ".*([Tt]upu|[Cc]ycle\\.js).*" prose != null) (
      stripLinkedBrand (stripTicks (stripFences text))
    );

  unlinkedBrandPages =
    pages:
    map (p: p.name) (
      b.filter (
        p: hasBareBrand p.body || (p.frontmatter ? hero && hasBareBrand (p.frontmatter.hero.tagline or ""))
      ) pages
    );

  genericResultTitlePages =
    pages: map (p: p.name) (b.filter (p: b.match ".*title=\"result\".*" p.body != null) pages);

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
  yen.helpers.docs = docsHelper;

  # Ref-typed doc sections (zero string tags!)
  yen.kinds.section.fields = {
    title = yen.types.str;
    order = yen.types.int;
    requireChecks = yen.types.opt yen.types.bool true;
  };

  yen.section = {
    start = {
      title = "Start Here";
      order = 1;
    };
    model = {
      title = "Modeling Your Fleet";
      order = 2;
    };
    behavior = {
      title = "Composing Features";
      order = 3;
    };
    datalog = {
      title = "Verification & Queries";
      order = 4;
    };
    std = {
      title = "Libraries, Kits & Targets";
      order = 5;
    };
    recipes = {
      title = "Real-World Recipes";
      order = 6;
    };
    migrate = {
      title = "Adoption & Automation";
      order = 7;
    };
    reference = {
      title = "Reference";
      order = 8;
      requireChecks = false;
    };
    project = {
      title = "Project";
      order = 9;
      requireChecks = false;
    };
  };

  yen.kinds.page = {
    fields = {
      title = yen.types.str;
      section = yen.kinds.section;
      target = yen.types.str;
      order = yen.types.opt yen.types.int 100;
      summary = yen.types.str;
      body = yen.types.str;
      route = yen.types.derive yen.types.str (p: "${p.section.name}/${p.name}");
      frontmatter = yen.types.opt yen.types.attrs { };
      readmeOnly = yen.types.opt yen.types.bool false;
      badge = yen.types.maybe yen.types.str;
      checks = yen.types.opt (yen.types.attrsOf yen.types.bool) { };
      checkCount = yen.types.derive yen.types.int (p: b.length (b.attrNames p.checks));
    };
    sinks = {
      markdown = {
        reduce = yen.reduce.one;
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
        reduce = yen.reduce.merge;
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
        reduce = yen.reduce.merge;
        into.out = { repoFiles, ... }: { inherit repoFiles; };
      };
      siteFiles = {
        reduce = yen.reduce.merge;
        into.out = { siteFiles, ... }: { inherit siteFiles; };
      };
      sidebar.reduce = yen.reduce.list;
      assertions = {
        reduce = yen.reduce.merge;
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
          label = plainText page.title;
          slug = page.route;
        }
        // (if page.badge != null then { inherit (page) badge; } else { });
      };
  };

  yen.aspects.build-sidebar = {
    at = yen.root;
    cycle =
      { tree, sidebar, ... }:
      {
        siteFiles."docs/src/sidebar.json" = renderSidebar (tree.instances yen.kinds.section) sidebar;
      };
  };

  yen.aspects.verify-site = {
    at = yen.root;
    cycle =
      { tree, ... }:
      (pages: {
        assertions = {
          "site.links-resolve" = brokenLinks pages == [ ];
          "site.tupu-cycle-linked" = unlinkedBrandPages pages == [ ];
          "site.no-generic-result-title" = genericResultTitlePages pages == [ ];
          "site.std-linked" = unlinkedStdPages pages == [ ];
          "site.std-links-hit-definitions" = missedStdDefs == [ ];
        };
      })
        (tree.instances yen.kinds.page);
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

  yen.invariants.every-content-page-has-checks =
    { P, S }:
    {
      bad = P;
      pos = [
        (yen.facts.page.section P S)
        (yen.facts.section.requireChecks S true)
        (yen.facts.page.checkCount P 0)
      ];
    };
}
