{
  yen,
  at,
  ...
}:
{
  # Derive multi-hop reachability in pure Nix — terminates cleanly even with cycles.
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

  # Any host with a multi-hop route to `vault` gets a Vault SSH matchBlock.
  yen.relations.canReachVault =
    { S }:
    {
      head = yen.relations.canReachVault S;
      pos = [ (yen.relations.reaches S yen.host.vault) ];
    };

  yen.aspects.vault-ssh = {
    at = yen.relations.canReachVault;
    nixos.programs.ssh.extraConfig = "Host vault\n  ForwardAgent no";
  };

  # Inline rule: every host with a direct `jumpVia` gets ProxyJump wired to its hop's IP.
  yen.aspects.proxy-jump = {
    at = at.rule (
      { S, Y }:
      {
        pos = [ (yen.facts.host.jumpVia S Y) ];
      }
    );
    nixos =
      { host, ... }:
      {
        environment.variables.SSH_JUMP_HOST = host.jumpVia.addr;
      };
  };
}
