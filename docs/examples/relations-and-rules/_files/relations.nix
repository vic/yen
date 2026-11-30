{
  yen,
  at,
  datalog,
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

  # Count the hosts each host reaches with `datalog.count`; `Y` lives only inside the count.
  yen.relations.reachCount =
    {
      S,
      N,
      Y,
    }:
    {
      head = yen.relations.reachCount S N;
      pos = [ (yen.facts.kind yen.kinds.host S) ];
      aggs = [
        (datalog.count {
          out = N;
          pos = [ (yen.relations.reaches S Y) ];
        })
      ];
    };

  yen.aspects.two-hops = {
    at = at.rule (
      { S }:
      {
        scope = S;
        pos = [ (yen.relations.reachCount S 2) ];
      }
    );
    nixos.environment.variables.REACH_COUNT = "2";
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
