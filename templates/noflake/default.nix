# Pure-Nix Yen fleet with zero flake requirement.
# Override `yen` / `std` via `--arg` for offline or pinned sources (for example `npins`).
{
  yenSrc ? builtins.fetchTarball {
    url = "https://github.com/vic/yen/archive/b0edd7fe76ba9fe00c009dc0e9240fdb6fce3c2b.tar.gz";
    sha256 = "0brb3ccah0sbvh2gxk91r9z25218sz2la52sr8j8ng0md0lbffj1";
  },
  yen ? import yenSrc,
  std ? import (yenSrc + "/std") yen,
}:
yen.eval {
  args = {
    inherit std;
  };
  modules = ./modules;
}
