{ yen, ... }:
{
  yen.aspects.base = {
    at = yen.kinds.host;
    packages = "git";
  };

  yen.aspects.alpha-tools = {
    at = yen.host.alpha;
    packages = "htop";
  };
}
