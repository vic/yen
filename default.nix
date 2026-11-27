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
  leavesOf =
    path: dir:
    b.concatLists (
      b.attrValues (
        b.mapAttrs (
          n: kind:
          if kind == "directory" then
            leavesOf (path ++ [ n ]) (dir + "/${n}")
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
        ) (b.readDir dir)
      )
    );
  clashesIn =
    all:
    b.filter (
      p:
      p.a.file != p.c.file
      && b.length p.a.leaf <= b.length p.c.leaf
      && b.genList (b.elemAt p.c.leaf) (b.length p.a.leaf) == p.a.leaf
    ) (b.concatMap (a: map (c: { inherit a c; }) all) all);
  checked =
    all:
    if clashesIn all == [ ] then
      all
    else
      b.abort "yen: path clash: ${(b.head (clashesIn all)).a.file} and ${(b.head (clashesIn all)).c.file}";
  libLeaves = b.sort (x: y: x.rel < y.rel) (checked (leavesOf [ ] ./lib));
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
    b.foldl' (acc: l: union acc (nest l.leaf (import l.file self))) base (checked leaves);
  baseMeta = {
    _meta = {
      inherit engineHash;
      files = map (l: l.rel) libLeaves;
      importFile = import;
    };
  };
  self = unite baseMeta libLeaves self;
in
{
  lib = self.api;
  inherit (self.api)
    eval
    mkFlake
    at
    types
    reduce
    cycle
    ;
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
