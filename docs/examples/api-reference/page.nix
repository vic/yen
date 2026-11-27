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

  renderedList = b.concatStringsSep "\n" (map (d: "- `${d}`") docLines);
in
{
  yen.page.api-reference = {
    title = "API Reference";
    section = yen.section.reference;
    target = "docs/api-reference.md";
    order = 200;
    summary = "Complete public API surface generated mechanically from `lib/api.nix` doc comments.";
    checks = {
      all-top-symbols-documented = missingTop == [ ];
      all-nested-symbols-documented = missingNested == [ ];
      has-substantial-api-docs = b.length docLines >= 70;
    };
    body = ''
      Every line below is extracted mechanically from `#:` comments in `lib/api.nix` and verified against `yen.lib`:

      ${renderedList}
    '';
  };
}
