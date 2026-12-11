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

  # 1. Checked ref enum instead of string tags.
  yen.kinds.env = { };
  yen.env = {
    prod = { };
    dev = { };
  };

  yen.kinds.host.fields.env = yen.types.opt yen.kinds.env yen.env.dev;

  yen.host.web = {
    env = yen.env.prod;
    addr = "198.51.100.10";
  };
  yen.host.db = {
    env = yen.env.prod;
    addr = "198.51.100.20";
  };

  # 2. Expressive `at` selector using checked refs.
  yen.aspects.prod-ssh = {
    at = yen.at.all [
      yen.kinds.host
      (yen.kinds.host.where { env = yen.env.prod; })
    ];
    nixos.services.openssh.enable = true;
  };

  # 3. Compare refs with `yen.same`, never raw string equality; query `tree.instances` directly.
  yen.aspects.peers = {
    at = yen.kinds.host;
    cycle =
      { host, tree, ... }:
      {
        out.peers.${host.name} = map (h: h.name) (
          b.filter (h: !(yen.same h host)) (tree.instances yen.kinds.host)
        );
      };
  };

  # 4. Nested aspects: group under namespaces (`net.firewall`) or nest child aspects (`aspects.<name>`).
  yen.aspects.net.firewall = {
    at = yen.kinds.host.where { env = yen.env.prod; };
    firewall.tcp = [ 22 ];
  };
  yen.aspects.user.aspects.gui = {
    at = yen.kinds.host.where { env = yen.env.prod; };
    nixos.boot.kernel.sysctl."kernel.dmesg_restrict" = 1;
  };
}
