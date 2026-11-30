# Stage 1: single-pass deterministic module loader with built-in `_`-skipping directory walk.
# Uses `self._meta.importFile` injected by `default.nix` (zero `import` keyword in `lib/`).
self:
let
  b = builtins;
  h = self._core.helpers;
  importFile = self._meta.importFile;

  isEvalSpec =
    x:
    b.isAttrs x
    && x ? modules
    && !(x ? yen)
    && !(x ? imports)
    && b.all (
      k:
      b.elem k [
        "args"
        "modules"
      ]
    ) (b.attrNames x);

  normalizeInput =
    spec:
    if isEvalSpec spec then
      {
        args = spec.args or { };
        inherit (spec) modules;
      }
    else
      {
        args = { };
        modules = spec;
      };

  isNixFile = n: b.match ".*\\.nix" n != null;
  isIgnored = n: h.hasPrefix "_" n;

  walkDirEntry =
    dir: entries: n:
    if isIgnored n then
      [ ]
    else if entries.${n} == "directory" then
      walkDir (dir + "/${n}")
    else if (entries.${n} == "regular" || entries.${n} == "symlink") && isNixFile n then
      [ (dir + "/${n}") ]
    else
      [ ];

  walkDir = dir: (entries: b.concatMap (walkDirEntry dir entries) (h.names entries)) (b.readDir dir);

  expandPath = p: if b.readFileType p == "directory" then walkDir p else [ p ];

  expandItem =
    item:
    if b.isList item then
      b.concatMap expandItem item
    else if b.isPath item then
      expandPath item
    else
      [ item ];

  allowedRootKeys = [
    "imports"
    "yen"
    "_file"
  ];

  rootKeyErrors =
    origin: body:
    map (
      k:
      h.errWith origin "unknown top-level module key `${k}` (put Yen declarations inside `yen = { ... }`)"
        {
          code = "unknown-module-key";
          path = [ k ];
          near = h.near k allowedRootKeys;
          want = allowedRootKeys;
          fix = "move `${k}` inside `yen = { ... }` or use `imports`";
        }
    ) (b.filter (k: !(b.elem k allowedRootKeys)) (h.names body));

  evalBody = base: item: if b.isFunction item then item base else item;

  visitExpanded =
    base: ancestors: st: item:
    if b.isList item || b.isPath item then
      b.foldl' (visitOne base ancestors) st (expandItem item)
    else
      visitOne base ancestors st item;

  visitPath =
    base: ancestors: st: p:
    (
      key:
      if ancestors ? ${key} then
        st
        // {
          errors = st.errors ++ [
            (h.errWith key "cyclic module import `${key}`" {
              code = "import-cycle";
              path = [ key ];
              fix = "break the `imports` cycle between these modules";
            })
          ];
        }
      else if st.visited ? ${key} then
        st
      else
        loadBody base (ancestors // { ${key} = true; }) (
          st
          // {
            visited = st.visited // {
              ${key} = true;
            };
          }
        ) key key (b.hashFile "sha256" p) (evalBody base (importFile p))
    )
      (toString p);

  inlineKey = st: "<inline:${toString st.nextInline}>";

  visitNonPath =
    base: ancestors: st: item:
    if !(b.isAttrs item || b.isFunction item) then
      st
      // {
        errors = st.errors ++ [
          (h.errWith "<module>" "invalid module of type `${b.typeOf item}`" {
            code = "bad-module";
            got = b.typeOf item;
            fix = "pass a path, directory, attrset, function `{ yen, ... }: { ... }`, or list";
          })
        ];
      }
    else
      loadBody base ancestors (st // { nextInline = st.nextInline + 1; }) (inlineKey st) null "inline" (
        evalBody base item
      );

  visitOne =
    base: ancestors: st: item:
    if b.isList item then
      b.foldl' (visitOne base ancestors) st item
    else if b.isPath item then
      b.foldl' (visitPath base ancestors) st (expandPath item)
    else
      visitNonPath base ancestors st item;

  attachParent = prevMods: idx: origin: file: hash: body: ownErrors: childRes: {
    modules =
      prevMods
      ++ [
        {
          inherit
            idx
            origin
            file
            hash
            ;
          yen = body.yen or { };
        }
      ]
      ++ childRes.modules;
    inherit (childRes) visited nextInline nextIdx;
    errors = ownErrors ++ childRes.errors;
  };

  loadBodyChildren =
    base: ancestors: st: origin: file: hash: body: idx:
    if !(body ? imports) then
      {
        modules = st.modules ++ [
          {
            inherit
              idx
              origin
              file
              hash
              ;
            yen = body.yen or { };
          }
        ];
        inherit (st) visited nextInline nextIdx;
        errors = st.errors ++ rootKeyErrors origin body;
      }
    else if !b.isList body.imports then
      {
        inherit (st)
          modules
          visited
          nextInline
          nextIdx
          ;
        errors = st.errors ++ [
          (h.errWith origin "`imports` must be a list of modules or paths" {
            code = "bad-module";
            path = [ "imports" ];
            got = b.typeOf body.imports;
            fix = "write `imports = [ ./file.nix ];`";
          })
        ];
      }
    else
      attachParent st.modules idx origin file hash body (st.errors ++ rootKeyErrors origin body) (
        visitExpanded base ancestors (
          st
          // {
            modules = [ ];
            errors = [ ];
          }
        ) body.imports
      );

  loadBody =
    base: ancestors: st: origin: file: hash: body:
    if !b.isAttrs body || h.isRef body then
      st
      // {
        errors = st.errors ++ [
          (h.errWith origin "module must return an attrset, got `${b.typeOf body}`" {
            code = "bad-module";
            got = b.typeOf body;
            fix = "return `{ imports ? []; yen ? {}; }`";
          })
        ];
      }
    else
      loadBodyChildren base ancestors (
        st // { nextIdx = st.nextIdx + 1; }
      ) origin file hash body st.nextIdx;

  rekeyModules = mods: b.genList (i: (b.elemAt mods i) // { idx = i; }) (b.length mods);

  loadWith = args: raw: {
    modules = rekeyModules raw.modules;
    loadErrors = raw.errors;
    inherit args;
    modulesHash = b.hashString "sha256" (
      b.toJSON (
        map (m: {
          inherit (m) origin hash;
        }) raw.modules
      )
    );
  };

  load =
    refEnv: rawSpec:
    (
      norm:
      (
        base:
        loadWith norm.args (
          visitOne base { } {
            modules = [ ];
            visited = { };
            nextInline = 0;
            nextIdx = 0;
            errors = [ ];
          } norm.modules
        )
      )
        (
          {
            at = self.api.at;
            types = self.api.types;
            reduce = self.api.reduce;
            cycle = self.api.cycle;
            datalog = self.api.datalog;
            inherit (self.api) sql;
          }
          // norm.args
          // {
            yen = refEnv;
          }
        )
    )
      (normalizeInput rawSpec);
in
{
  inherit load normalizeInput;
}
