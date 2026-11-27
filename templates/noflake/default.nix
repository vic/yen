# Pure-Nix Yen fleet with zero flake requirement.
{
  yen ? import ../..,
  std ? import ../../std yen,
}:
yen.eval {
  args = {
    inherit std;
  };
  modules = ./modules;
}
