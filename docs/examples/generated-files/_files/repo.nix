{
  yen,
  types,
  reduce,
  ...
}:
let
  b = builtins;
in
{
  yen.kinds.host = {
    fields.addr = types.str;
    sinks.readmeRow = {
      reduce = reduce.one;
      intoParent.readmeRows = { readmeRow, ... }: readmeRow;
    };
  };

  yen.kinds.root = {
    spawns.host = _: yen.host;
    sinks = {
      readmeRows = {
        reduce = reduce.list;
        into.repoFiles =
          { readmeRows, ... }:
          {
            "README.md" = "# Fleet\n\n" + b.concatStringsSep "\n" readmeRows + "\n";
          };
      };
      repoFiles = {
        reduce = reduce.merge;
        into.out = { repoFiles, ... }: { files = repoFiles; };
      };
    };
  };

  yen.host.api.addr = "192.0.2.10";
  yen.host.db.addr = "192.0.2.11";

  yen.aspects.host-doc = {
    at = yen.kinds.host;
    readmeRow = { host, ... }: "- **${host.name}** (`${host.addr}`)";
  };
}
