{ yen, ... }:
{
  # Yen fills `host` and leaves `pkgs` open in `__functionArgs` for NixOS
  yen.aspects.web-mod = {
    at = yen.kinds.host;
    nixos =
      { host, pkgs, ... }:
      {
        hostName = host.name;
        inherit (host) addr;
        hasCurl = pkgs.curl;
      };
  };
}
