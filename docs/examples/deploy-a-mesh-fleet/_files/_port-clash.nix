{ yen, ... }:
{
  yen.assemblies.shadow = yen.kits.replicated {
    worker = {
      at = yen.host.app;
      settings = {
        basePort = 3001;
        replicas = 1;
      };
    };
  };
}
