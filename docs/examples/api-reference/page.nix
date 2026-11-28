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
  lines = b.filter b.isString (b.split "\n" apiText);
  docLines = b.concatMap (
    line:
    (m: if m != null then [ (b.head m) ] else [ ]) (b.match "[[:space:]]*#:[[:space:]]+(yen\\..*)" line)
  ) lines;

  # Verify every top-level symbol in `yenPkg.lib` has a `#: yen.<name> ` doc comment!
  topNames = b.attrNames yenPkg.lib;
  missingTop = b.filter (
    name: !(b.any (d: b.match "yen\\.${name}[[:space:]].*" d != null) docLines)
  ) topNames;

  # Verify nested groups (`types`, `reduce`, `at`, `cycle`, `graphs`, `datalog`) are 100% documented!
  checkGroup =
    grp:
    b.filter (name: !(b.any (d: b.match "yen\\.${grp}\\.${name}[[:space:]].*" d != null) docLines)) (
      b.attrNames yenPkg.lib.${grp}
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
        "| `${escapeCell (b.elemAt m 0)}` | ${escapeCell (linkBrands (escapeMdxOutsideTicks (b.elemAt m 1)))} |"
      else
        "| `` ${escapeCell d} `` | |"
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
    };
    body = ''
      Every row below is extracted mechanically from `#:` comments in `lib/api.nix` and verified against `yen.lib`:

      ${renderedTable}
    '';
  };
}
