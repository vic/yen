# Evaluate the ```nix blocks of a GitHub issue as one Yen fleet (`block-N.nix` in `blocks`).
# CI: nix-instantiate --eval --strict --json --restrict-eval -I yen=... -I nixpkgs=... -I blocks=... \
#       --expr 'import ./docs/issue/eval.nix { yen = <yen>; nixpkgs = <nixpkgs>; blocks = <blocks>; }'
{
  yen,
  nixpkgs,
  blocks,
}:
let
  b = builtins;
  Y = import yen;
  files = map (f: blocks + "/${f}") (
    b.sort b.lessThan (
      b.filter (f: b.match "block-[0-9]+\\.nix" f != null) (b.attrNames (b.readDir blocks))
    )
  );
  r = Y.eval {
    args.lib = import (nixpkgs + "/lib");
    modules = files;
  };
in
Y.types.jsonSafe {
  modules = b.length files;
  inherit (r) ok errors undefined;
  scopes = map (s: s.id) r.scopes;
  active = b.mapAttrs (_: v: b.filter (id: v.${id}) (b.attrNames v)) r.active;
  check = {
    inherit (r.check)
      ok
      violations
      incomplete
      opaque
      ;
  };
}
