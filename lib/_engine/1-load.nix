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
    &&
      b.removeAttrs x [
        "args"
        "modules"
      ] == { };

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

  walkDir =
    dir:
    (
      entries:
      b.concatMap (
        n:
        if b.substring 0 1 n == "_" then
          [ ]
        else if entries.${n} == "directory" then
          walkDir (dir + "/${n}")
        else if
          (entries.${n} == "regular" || entries.${n} == "symlink") && b.match ".*\\.nix" n != null
        then
          [ (dir + "/${n}") ]
        else
          [ ]
      ) (b.attrNames entries)
    )
      (b.readDir dir);

  expandPath = p: if b.readFileType p == "directory" then walkDir p else [ p ];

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
    ) (b.attrNames (b.removeAttrs body allowedRootKeys));

  failWith = st: error: st // { errors = st.errors ++ [ error ]; };

  # `cx`: { base; ancestors; }, the module arguments and the files whose imports led here.
  # `m`: { origin; file; hash; body; }, one module before and after its function is called.
  loadPath =
    cx: st: p:
    (
      key:
      if cx.ancestors ? ${key} then
        failWith st (
          h.errWith key "cyclic module import `${key}`" {
            code = "import-cycle";
            path = [ key ];
            fix = "break the `imports` cycle between these modules";
          }
        )
      else if st.visited ? ${key} then
        st
      else
        loadModule
          (
            cx
            // {
              ancestors = cx.ancestors // {
                ${key} = true;
              };
            }
          )
          (
            st
            // {
              visited = st.visited // {
                ${key} = true;
              };
            }
          )
          {
            origin = key;
            file = key;
            hash = b.hashFile "sha256" p;
            body = importFile p;
          }
    )
      (toString p);

  loadItem =
    cx: st: item:
    if b.isPath item then
      b.foldl' (loadPath cx) st (expandPath item)
    else if b.isList item then
      b.foldl' (loadItem cx) st item
    else if b.isAttrs item || b.isFunction item then
      loadModule cx (st // { nextInline = st.nextInline + 1; }) {
        origin = "<inline:${toString st.nextInline}>";
        file = null;
        hash = "inline";
        body = item;
      }
    else
      failWith st (
        h.errWith "<module>" "invalid module of type `${b.typeOf item}`" {
          code = "bad-module";
          got = b.typeOf item;
          fix = "pass a path, directory, attrset, function `{ yen, ... }: { ... }`, or list";
        }
      );

  loadModule =
    cx: st: m:
    (
      body:
      if !(b.isAttrs body) || h.isRef body then
        failWith st (
          h.errWith m.origin "module must return an attrset, got `${b.typeOf body}`" {
            code = "bad-module";
            got = b.typeOf body;
            fix = "return `{ imports ? []; yen ? {}; }`";
          }
        )
      else if body ? imports && !(b.isList body.imports) then
        failWith st (
          h.errWith m.origin "`imports` must be a list of modules or paths" {
            code = "bad-module";
            path = [ "imports" ];
            got = b.typeOf body.imports;
            fix = "write `imports = [ ./file.nix ];`";
          }
        )
      else
        b.foldl' (loadItem cx) (
          st
          // {
            modules = st.modules ++ [
              {
                inherit (m) origin file hash;
                yen = body.yen or { };
              }
            ];
            errors = st.errors ++ rootKeyErrors m.origin body;
          }
        ) (body.imports or [ ])
    )
      (if b.isFunction m.body then m.body cx.base else m.body);

  loadWith = args: raw: {
    modules = b.genList (i: b.elemAt raw.modules i // { idx = i; }) (b.length raw.modules);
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
      spec:
      loadWith spec.args (
        loadItem
          {
            base = spec.args // {
              yen = refEnv;
            };
            ancestors = { };
          }
          {
            modules = [ ];
            visited = { };
            nextInline = 0;
            errors = [ ];
          }
          spec.modules
      )
    )
      (normalizeInput rawSpec);
in
{
  inherit load;
}
