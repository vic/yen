{
  yen,
  std,
  ...
}:
let
  b = builtins;
in
{
  imports = [ std.modules.all ];

  # Collect flake inputs, CI build targets, and README rows from live hosts & features.
  yen.kinds.root.sinks = {
    flakeInputs = {
      reduce = yen.reduce.merge;
      into.out = { flakeInputs, ... }: { inherit flakeInputs; };
    };
    ciHosts.reduce = yen.reduce.list;
    readmeRows.reduce = yen.reduce.list;
    repoFiles = {
      reduce = yen.reduce.merge;
      into.out = { repoFiles, ... }: { inherit repoFiles; };
    };
  };

  yen.host.api.addr = "198.51.100.10";
  yen.host.db.addr = "198.51.100.11";

  # Any feature declares the flake input it needs right beside its config.
  yen.aspects.sops-feature = {
    at = yen.root;
    flakeInputs.sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  # Every host automatically registers itself in the CI matrix and README table.
  yen.aspects.host-inventory = {
    at = yen.kinds.host;
    ciHosts = { host, ... }: host.name;
    readmeRows = { host, ... }: "| `${host.name}` | `${host.addr}` |";
  };

  # Render both generated repo files from the live sinks.
  yen.aspects.render-repo-files = {
    at = yen.root;
    cycle =
      { ciHosts, readmeRows, ... }:
      {
        repoFiles = {
          "HOSTS.md" = b.concatStringsSep "\n" (
            [
              "| Host | Address |"
              "| --- | --- |"
            ]
            ++ readmeRows
          );
          ".github/workflows/hosts.json" = b.toJSON {
            matrix.host = ciHosts;
          };
        };
      };
  };
}
