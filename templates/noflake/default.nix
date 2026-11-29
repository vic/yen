# Pure-Nix Yen fleet with zero flake requirement.
# Override `yen` / `std` via `--arg` for offline or pinned sources (for example `npins`).
{
  yenSrc ? builtins.fetchTarball "https://github.com/vic/yen/archive/main.tar.gz",
  yen ? import yenSrc,
  std ? import (yenSrc + "/std") yen,
}:
yen.eval {
  args = {
    inherit std;
  };
  modules = ./modules;
}
