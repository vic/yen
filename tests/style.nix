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
    (
      parts:
      b.concatStringsSep "\"\"" (
        b.genList (i: if i / 2 * 2 == i then b.elemAt parts i else "") (b.length parts)
      )
    )
      (b.filter b.isString (b.split "''" (b.replaceStrings [ "'''" "''\$" ] [ "" "" ] text)));
  isCommentLine = line: b.match "[[:space:]]*#.*" line != null;
  stripComment = line: if isCommentLine line then "" else b.head (b.split "#.*" line);
  stripQuotes =
    s: b.concatStringsSep "\"\"" (b.filter b.isString (b.split "\"([^\"\\\\]|\\\\.)*\"" s));
  cleanLine = line: stripQuotes (stripComment line);

  hasToken = tok: line: b.match "(^|.*[^[:alnum:]_-])${tok}([^[:alnum:]_-].*|$)" line != null;
  countToken = tok: lines: b.length (b.filter (hasToken tok) lines);

  checkCleanLines = allowImport: path: lines: {
    inherit path;
    lets = countToken "let" lines;
    bad = b.filter (tok: countToken tok lines > 0) (
      [
        "with"
        "rec"
        "throw"
        "abort"
        "assert"
      ]
      ++ (if allowImport then [ ] else [ "import" ])
    );
  };

  checkOneFile =
    allowImport: f:
    checkCleanLines allowImport f.path (map cleanLine (linesOf (stripIndented (b.readFile f.file))));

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
