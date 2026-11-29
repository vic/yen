{ yen, ... }:
{
  yen.user.dev.email = "dev@example.org";

  yen.host.box = {
    addr = "198.51.100.10";
    users = [ yen.user.dev ];
  };

  # A user feature declares `"vscode"` unfree right beside installing it — it bubbles to `box`!
  yen.aspects.code-editor = {
    at = yen.user.dev;
    unfree = [ "vscode" ];
    hm.programs.vscode.enable = true;
  };

  # A service declares its port, secret, and /persist folder all in one aspect.
  yen.aspects.app-service = {
    at = yen.host.box;
    firewall.tcp = [ 8080 ];
    persist.directories = [ "/var/lib/app" ];
    services.app.port = 8080;
    secrets."app-key".path = "/run/secrets/app-key";
  };
}
