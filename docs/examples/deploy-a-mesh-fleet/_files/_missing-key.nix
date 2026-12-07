{ yen, ... }:
{
  yen.assemblies.secrets = yen.kits.agenix {
    host = {
      at = yen.host.edge;
      settings.requireKey = true;
    };
  };
}
