# Yen: pure-Nix reactive configuration engine. Builtins only.
# A leaf under lib/ is `self: value` (or `_: value`), united at its path into one fixpoint `self`.
let
  b = builtins;
  stem = n: b.substring 0 (b.stringLength n - 4) n;
  nest = path: v: if path == [ ] then v else { ${b.head path} = nest (b.tail path) v; };
  union =
    a: c:
    a
    // b.mapAttrs (
      k: v:
      if a ? ${k} then
        if b.isAttrs a.${k} && b.isAttrs v then union a.${k} v else b.abort "yen: attr '${k}' defined twice"
      else
        v
    ) c;
  # `x.nix` beside a directory `x` with leaves would define one attr in two files.
  apart =
    dir: entries: n: leaves:
    if leaves != [ ] && entries ? "${n}.nix" then
      b.abort "yen: path clash: ${toString dir}/${n}.nix and ${toString (b.head leaves).file}"
    else
      leaves;
  leavesIn =
    path: dir: entries:
    b.concatMap (
      n:
      if entries.${n} == "directory" then
        apart dir entries n (leavesOf (path ++ [ n ]) (dir + "/${n}"))
      else if b.match ".*\\.nix" n != null then
        [
          {
            inherit path;
            file = dir + "/${n}";
            rel = b.concatStringsSep "/" (path ++ [ n ]);
            leaf = path ++ [ (stem n) ];
          }
        ]
      else
        [ ]
    ) (b.attrNames entries);
  leavesOf = path: dir: leavesIn path dir (b.readDir dir);
  libLeaves = leavesOf [ ] ./lib;
  engineHash = b.hashString "sha256" (
    b.toJSON (
      map (l: {
        path = l.rel;
        hash = b.hashFile "sha256" l.file;
      }) libLeaves
    )
  );
  unite =
    base: leaves: self:
    b.foldl' (acc: l: union acc (nest l.leaf (import l.file self))) base leaves;
  baseMeta = {
    _meta = {
      inherit engineHash;
      files = map (l: l.rel) libLeaves;
      importFile = import;
    };
  };
  self = unite baseMeta libLeaves self;
in
self.api
// {
  loader = {
    inherit
      self
      stem
      leavesOf
      unite
      engineHash
      ;
  };
}
