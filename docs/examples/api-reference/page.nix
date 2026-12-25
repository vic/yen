# Reference: API surface generated mechanically from `#:` doc comments in `lib/api.nix`!
{
  yen,
  yenPkg,
  rootDir,
  ...
}:
let
  b = builtins;
  apiText = b.readFile (rootDir + "/lib/api.nix");
  splitLines = s: b.filter b.isString (b.split "\n" s);
  lines = splitLines apiText;
  lineAt = i: b.elemAt lines i;
  docMatch = line: b.match "[[:space:]]*#:[[:space:]]+(yen\\..*)" line;
  docLines = b.concatMap (line: (m: if m != null then [ (b.head m) ] else [ ]) (docMatch line)) lines;

  # Every documented symbol is exercised: a test, an example, std, agent, or a template uses `yen.<symbol>`.
  nixFiles =
    dir:
    b.concatLists (
      b.attrValues (
        b.mapAttrs (
          n: kind:
          if kind == "directory" then
            nixFiles (dir + "/${n}")
          else if b.match ".*\\.nix" n != null then
            [ (dir + "/${n}") ]
          else
            [ ]
        ) (b.readDir dir)
      )
    );
  corpus = b.concatStringsSep "\n" (
    map b.readFile (
      b.filter (p: b.match ".*/api-reference/.*" (toString p) == null) (
        b.concatMap nixFiles (
          map (d: rootDir + "/${d}") [
            "tests"
            "std"
            "agent"
            "templates"
            "docs/examples"
            "docs/modules"
          ]
        )
      )
    )
  );
  # `yen.at.where x` is a use of `at.where` and of `at`.
  usedPaths = map (m: b.elemAt m 1) (
    b.filter b.isList (b.split "(yen|yenPkg)\\.([A-Za-z0-9_]+(\\.[A-Za-z0-9_]+)*)" corpus)
  );
  usedSet = b.listToAttrs (
    b.concatMap (
      u:
      (
        segs:
        b.genList (i: {
          name = b.concatStringsSep "." (b.genList (b.elemAt segs) (i + 1));
          value = true;
        }) (b.length segs)
      )
        (dots u)
    ) usedPaths
  );
  docSymbol = d: b.head (b.match "yen\\.([A-Za-z0-9_.]+) .*" d);
  unexercised = b.filter (s: !(usedSet ? ${s})) (map docSymbol docLines);

  # Where each documented symbol is defined: start at the code line under its `#:` comment and
  # follow re-exports. A line that binds the name (`name = ...`) is the definition. A name in an
  # `inherit (A)` list, where the file binds `A = self.<path>;`, continues at the attribute position
  # in that lib/ leaf. A name in a bare `inherit` list continues at the file's top-level `name =`.
  # `every-symbol-links-to-its-definition` checks that every result is a binding of the name.
  dots = s: b.filter b.isString (b.split "\\." s);
  lastSeg = s: (p: b.elemAt p (b.length p - 1)) (dots s);
  isBinding = name: line: b.match "[[:space:]]*${name} =.*" line != null;
  numbered = fileLines: b.genList (n: n + 1) (b.length fileLines);
  # `A = self._core.types;` -> { A = [ "_core" "types" ]; }
  aliasesIn =
    fileLines:
    b.listToAttrs (
      b.concatMap (
        l:
        (
          m:
          if m == null then
            [ ]
          else
            [
              {
                name = b.elemAt m 0;
                value = dots (b.elemAt m 1);
              }
            ]
        )
          (b.match "[[:space:]]*([A-Za-z]+) = self\\.([A-Za-z_.]+);" l)
      ) fileLines
    );
  relPath = file: b.substring (b.stringLength (toString rootDir) + 1) (-1) file;
  # Precompute `inherit` anchors once per file instead of scanning backwards per symbol.
  inheritEntries =
    fileLines:
    b.concatLists (
      b.genList (
        i:
        (
          m:
          if m == null then
            [ ]
          else
            [
              {
                line = i + 1;
                inherit m;
              }
            ]
        )
          (b.match "[[:space:]]*inherit( \\(([A-Za-z]+)\\))?.*" (b.elemAt fileLines i))
      ) (b.length fileLines)
    );
  ownerOf = entries: line: b.foldl' (acc: e: if e.line <= line then e.m else acc) null entries;
  # Precompute top-level two-space bindings (`  name = ...`) once per file for O(1) lookup.
  bindingsIn =
    fileLines:
    b.listToAttrs (
      b.concatLists (
        b.genList (
          i:
          (
            m:
            if m == null then
              [ ]
            else
              [
                {
                  name = b.head m;
                  value = i + 1;
                }
              ]
          )
            (b.match "  ([A-Za-z0-9_-]+) =.*" (b.elemAt fileLines i))
        ) (b.length fileLines)
      )
    );
  mkFileInfo = fileLines: {
    lines = fileLines;
    aliases = aliasesIn fileLines;
    owners = inheritEntries fileLines;
    bindings = bindingsIn fileLines;
  };
  apiFile = toString (rootDir + "/lib/api.nix");
  # Lazy per-file cache so lines, aliases, inherit anchors, and bindings are computed at most once.
  libFileInfo = b.listToAttrs (
    map (p: {
      name = toString p;
      value = mkFileInfo (if toString p == apiFile then lines else splitLines (b.readFile p));
    }) (nixFiles (rootDir + "/lib"))
  );
  resolve =
    name: file: line:
    (
      info:
      if isBinding name (b.elemAt info.lines (line - 1)) then
        {
          file = relPath file;
          inherit line;
        }
      else
        (
          owner:
          if owner == null then
            {
              file = relPath file;
              inherit line;
            }
          else if b.elemAt owner 1 != null && info.aliases ? ${b.elemAt owner 1} then
            (pos: resolve name pos.file pos.line) (
              b.unsafeGetAttrPos name (
                b.foldl' (acc: k: acc.${k}) yenPkg.loader.self info.aliases.${b.elemAt owner 1}
              )
            )
          else
            {
              file = relPath file;
              line = info.bindings.${name} or line;
            }
        )
          (ownerOf info.owners line)
    )
      (libFileInfo.${file} or (mkFileInfo (splitLines (b.readFile file))));
  # the symbol documented at api.nix line index i starts at the code line below it
  defAt = i: name: resolve name apiFile (i + 2);
  # doc line -> definition site, for the table links
  defs = b.listToAttrs (
    b.concatMap (
      i:
      (
        m:
        if m == null then
          [ ]
        else
          [
            {
              name = b.head m;
              value = defAt i (lastSeg (b.head (b.match "yen\\.([A-Za-z0-9_.]+) .*" (b.head m))));
            }
          ]
      )
        (docMatch (lineAt i))
    ) (b.genList (i: i) (b.length lines - 1))
  );
  defLinesOk = b.all (
    d:
    isBinding (lastSeg (b.head (b.match "yen\\.([A-Za-z0-9_.]+) .*" d))) (
      b.elemAt libFileInfo.${toString (rootDir + "/${defs.${d}.file}")}.lines (defs.${d}.line - 1)
    )
  ) docLines;

  # Verify every top-level symbol in `yenPkg` has a `#: yen.<name> ` doc comment!
  topNames = b.attrNames (b.removeAttrs yenPkg [ "loader" ]);
  missingTop = b.filter (
    name: !(b.any (d: b.match "yen\\.${name}[[:space:]].*" d != null) docLines)
  ) topNames;

  # Verify nested groups (`types`, `reduce`, `at`, `cycle`, `graphs`, `datalog`) are 100% documented!
  checkGroup =
    grp:
    b.filter (name: !(b.any (d: b.match "yen\\.${grp}\\.${name}[[:space:]].*" d != null) docLines)) (
      b.attrNames yenPkg.${grp}
    );

  missingNested = b.concatMap checkGroup [
    "types"
    "reduce"
    "at"
    "cycle"
    "graphs"
    "datalog"
  ];

  escapeMdxOutsideTicks =
    s:
    (
      parts:
      b.concatStringsSep "`" (
        b.genList (
          i:
          if i / 2 * 2 == i then
            b.replaceStrings [ "<" "{" ] [ "&lt;" "&#123;" ] (b.elemAt parts i)
          else
            b.elemAt parts i
        ) (b.length parts)
      )
    )
      (b.filter b.isString (b.split "`" s));

  docs = yen.helpers.docs;

  linkBrands =
    s:
    b.replaceStrings
      [
        "Tupu-inspired"
        "Cycle.js"
      ]
      [
        "${docs.tupu}-inspired"
        docs.cyclejs
      ]
      s;

  escapeCell = s: b.replaceStrings [ "|" ] [ "\\|" ] s;

  formatRow =
    d:
    (
      m:
      if m != null then
        "| [`${escapeCell (b.elemAt m 0)}`](${
          docs.srcLine defs.${d}.file defs.${d}.line
        }) | ${escapeCell (linkBrands (escapeMdxOutsideTicks (b.elemAt m 1)))} |"
      else
        "| [`` ${escapeCell d} ``](${docs.srcLine defs.${d}.file defs.${d}.line}) | |"
    )
      (b.match "(.*) -- (.*)" d);

  renderedTable = b.concatStringsSep "\n" (
    [
      "| Symbol | Description |"
      "| :--- | :--- |"
    ]
    ++ map formatRow docLines
  );
in
{
  yen.page.api-reference = {
    title = "API Reference";
    section = yen.section.reference;
    target = "docs/api-reference.md";
    order = 30;
    summary = "Complete public API surface generated mechanically from `lib/api.nix` doc comments.";
    checks = {
      all-top-symbols-documented = missingTop == [ ];
      all-nested-symbols-documented = missingNested == [ ];
      has-substantial-api-docs = b.length docLines >= 70;
      every-symbol-links-to-its-definition = defLinesOk;
      every-symbol-exercised = unexercised == [ ];
    };
    body = ''
      Every row below is extracted mechanically from `#:` comments in `lib/api.nix` and verified against `yen`. Each symbol links to the line on GitHub where it is defined:

      ${renderedTable}
    '';
  };
}
