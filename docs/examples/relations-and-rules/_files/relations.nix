{
  yen,
  at,
  ...
}:
{
  # Recursive multi-hop reachability written in pure Nix (zero strings)
  yen.relations.reaches = [
    (
      { X, Y }:
      {
        head = yen.relations.reaches X Y;
        pos = [ (yen.facts.host.jumpVia X Y) ];
      }
    )
    (
      {
        X,
        Y,
        Z,
      }:
      {
        head = yen.relations.reaches X Z;
        pos = [
          (yen.relations.reaches X Y)
          (yen.facts.host.jumpVia Y Z)
        ];
      }
    )
  ];

  # Any host with a multi-hop path to `vault` gets Vault SSH access config
  yen.relations.canReachVault =
    { S }:
    {
      head = yen.relations.canReachVault S;
      pos = [ (yen.relations.reaches S yen.host.vault) ];
    };

  yen.aspects.vault-ssh = {
    at = yen.relations.canReachVault;
    sshConfig.vaultAccess = true;
  };

  # Inline `at.rule` configures ProxyJump for any host with a direct `jumpVia` hop
  yen.aspects.proxy-jump = {
    at = at.rule (
      { S, Y }:
      {
        pos = [ (yen.facts.host.jumpVia S Y) ];
      }
    );
    sshConfig = { host, ... }: { proxyJump = host.jumpVia.addr; };
  };
}
