# Mechanical style enforcement across ALL Yen source and test Nix files:
# - <= 1 `let` per file (at top)
# - Zero `with`, `rec`, `throw`, `abort`, `assert`, `import` across `lib/` (and test suites)
# - Every public symbol in `lib/api.nix` carries a `#:` documentation comment
self:
let
  b = builtins;
  inherit (self.tests._shared) eq yes;

  nixFilesIn =
    rel: dir:
    b.concatLists (
      b.attrValues (
        b.mapAttrs (
          name: kind:
          if kind == "directory" then
            if name == "node_modules" || name == "dist" || name == ".astro" then
              [ ]
            else
              nixFilesIn "${rel}/${name}" (dir + "/${name}")
          else if b.match ".*\\.nix" name != null then
            [
              {
                path = "${rel}/${name}";
                file = dir + "/${name}";
              }
            ]
          else
            [ ]
        ) (b.readDir dir)
      )
    );

  libFiles = nixFilesIn "lib" ../lib;
  testFiles = nixFilesIn "tests" ../tests;
  stdFiles = if b.pathExists ../std then nixFilesIn "std" ../std else [ ];
  agentFiles = if b.pathExists ../agent then nixFilesIn "agent" ../agent else [ ];
  docsFiles = if b.pathExists ../docs then nixFilesIn "docs" ../docs else [ ];
  templateFiles = if b.pathExists ../templates then nixFilesIn "templates" ../templates else [ ];

  isEntrypoint =
    p:
    p == "tests/_run.nix" || p == "docs/issue/eval.nix" || b.match ".*/(flake|default)\\.nix" p != null;

  linesOf = text: b.filter b.isString (b.split "\n" text);
  stripIndented =
    text:
    if b.replaceStrings [ "''" ] [ "" ] text == text then
      text
    else
      (
        parts:
        b.concatStringsSep " " (
          b.genList (i: if i / 2 * 2 == i then b.elemAt parts i else "") (b.length parts)
        )
      )
        (b.filter b.isString (b.split "''" (b.replaceStrings [ "'''" "''\$" ] [ "" "" ] text)));

  stripStringsAndComments =
    text:
    b.concatStringsSep " " (
      b.filter b.isString (b.split "\"([^\"\\\\]|\\\\.)*\"|#[^\n]*" (stripIndented text))
    );

  badAllowedImport = [
    "with"
    "rec"
    "throw"
    "abort"
    "assert"
  ];
  badNoImport = badAllowedImport ++ [ "import" ];

  identChars = b.listToAttrs (
    b.genList (i: {
      name = b.substring i 1 "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-";
      value = true;
    }) 64
  );

  leftBoundaryOk =
    i: prev:
    if prev == "" then i == 0 else !(identChars ? ${b.substring (b.stringLength prev - 1) 1 prev});

  rightBoundaryOk =
    i: n: next:
    if next == "" then 2 * i + 2 == n - 1 else !(identChars ? ${b.substring 0 1 next});

  matchWords =
    parts:
    (
      n:
      b.concatMap (
        i:
        if
          leftBoundaryOk i (b.elemAt parts (2 * i)) && rightBoundaryOk i n (b.elemAt parts (2 * i + 2))
        then
          b.elemAt parts (2 * i + 1)
        else
          [ ]
      ) (b.genList (i: i) ((n - 1) / 2))
    )
      (b.length parts);

  tokensOf =
    text:
    b.mapAttrs (_: b.length) (
      b.groupBy (tok: tok) (
        matchWords (b.split "(let|with|rec|throw|abort|assert|import)" (stripStringsAndComments text))
      )
    );

  checkOneFile =
    allowImport: f:
    (counts: {
      inherit (f) path;
      lets = counts."let" or 0;
      bad = b.filter (tok: (counts.${tok} or 0) > 0) (
        if allowImport then badAllowedImport else badNoImport
      );
    })
      (tokensOf (b.readFile f.file));

  libResults = map (checkOneFile false) libFiles;
  testResults = map (checkOneFile false) (b.filter (f: !(isEntrypoint f.path)) testFiles);
  subflakeResults = map (f: checkOneFile (isEntrypoint f.path) f) (
    stdFiles ++ agentFiles ++ docsFiles ++ templateFiles
  );
  styleViolations = b.filter (r: r.lets > 1 || r.bad != [ ]) (
    libResults ++ testResults ++ subflakeResults
  );

  apiText = b.readFile ../lib/api.nix;
  apiDocCount = b.length (
    b.filter (line: b.match "[[:space:]]*#:[[:space:]]+yen\\..*" line != null) (linesOf apiText)
  );
  publicNames = b.attrNames self.api;
in
{
  zero-style-violations = eq styleViolations [ ];
  api-docs-present = yes (apiDocCount >= b.length publicNames);
  checked-lib-file-count = yes (b.length libFiles >= 17);
}
