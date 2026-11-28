{
  yen,
  at,
  types,
  reduce,
  ...
}:
let
  b = builtins;
in
{
  yen.kinds.env = { };
  yen.env.prod = { };
  yen.env.staging = { };

  yen.kinds.host = {
    fields = {
      env = yen.kinds.env;
      db = types.maybe yen.kinds.host;
      users = types.opt (types.listOf yen.kinds.user) [ ];
    };
    spawns.user =
      host:
      b.listToAttrs (
        map (u: {
          inherit (u) name;
          value = u;
        }) host.users
      );
    sinks = {
      nixos = {
        reduce = reduce.merge;
        into.out = { host, nixos, ... }: { nixos.${host.name} = nixos; };
      };
      hmUsers = {
        reduce = reduce.merge;
        into.out = { host, hmUsers, ... }: { hm.${host.name} = hmUsers; };
      };
    };
  };

  yen.kinds.user.sinks.hm = {
    reduce = reduce.merge;
    intoParent.hmUsers = { user, hm, ... }: { ${user.name} = hm; };
  };

  yen.kinds.root.spawns.host = _: yen.host;

  yen.user.alice = { };
  yen.host.pg.env = yen.env.prod;
  yen.host.web = {
    env = yen.env.prod;
    db = yen.host.pg;
    users = [ yen.user.alice ];
  };

  # Pointing web.db at pg installs PostgreSQL on pg automatically
  yen.aspects.postgres = {
    at = at.targetOf yen.kinds.host.fields.db at.any;
    nixos = {
      services.postgresql.enable = true;
      networking.firewall.allowedTCPPorts = [ 5432 ];
    };
  };

  # One feature configures both NixOS and Home Manager
  yen.aspects.dev-tools = {
    at = yen.kinds.host;
    nixos.virtualisation.docker.enable = true;
    on.user.hm.programs.zsh.shellAliases.d = "docker";
  };

  # Whole-fleet Datalog invariant: a host and its database must share an env
  yen.invariants.db-same-env =
    {
      H,
      D,
      E1,
      E2,
    }:
    {
      bad = H;
      pos = [
        (yen.facts.host.db H D)
        (yen.facts.host.env H E1)
        (yen.facts.host.env D E2)
      ];
      when = [ (E1.neq E2) ];
    };
}
