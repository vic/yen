# Kit `sshd`: real OpenSSH server with hardened defaults, firewall port, and exported port.
{ types, ... }:
{
  yen.kits.sshd.roles.server = {
    min = 1;
    settings = {
      port = types.opt types.port 22;
      passwordAuth = types.opt types.bool false;
      permitRootLogin = types.opt types.bool false;
    };
    exports.port = types.port;
    emit = { settings, ... }: {
      exports.port = settings.port;
    };
    firewall = { settings, ... }: {
      tcp = [ settings.port ];
    };
    nixos = { settings, ... }: {
      services.openssh = {
        enable = true;
        ports = [ settings.port ];
        settings = {
          PasswordAuthentication = settings.passwordAuth;
          PermitRootLogin = if settings.permitRootLogin then "prohibit-password" else "no";
        };
      };
    };
  };
}
