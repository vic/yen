# Security & governance tests for `yen/agent`:
# Specifically proves every Yen v1 vulnerability is eliminated:
# 1. `stage` catches `law-change` even when `change` takes `{ lib, yen, ... }:`!
# 2. `floor` catches untrusted multi-file aspects!
# 3. `grants` enforces ref-typed sink/scope permissions & monotonic `narrow`!
# 4. `program.retract` and `without.withoutAspect` work cleanly!
{
  yen,
  agent,
}:
let
  b = builtins;

  fakeLib = {
    id = x: x;
  };

  baseMod =
    {
      yen,
      ...
    }:
    {
      yen.kinds.root.spawns.host = _: yen.host;
      yen.kinds.host = {
        fields.port = yen.types.int;
        sinks = {
          ports = {
            reduce = yen.reduce.set;
            into.out = { host, ports, ... }: { ports.${host.name} = ports; };
          };
          secrets = {
            reduce = yen.reduce.list;
            into.out = { host, secrets, ... }: { secrets.${host.name} = secrets; };
          };
        };
      };
      yen.host.web.port = 443;
      yen.host.db.port = 5432;
      yen.aspects.base-web = {
        at = yen.host.web;
        ports = 443;
      };
      yen.invariants.no-ssh-on-db = { H }: {
        bad = H;
        pos = [
          (yen.facts.instance H yen.host.db)
          (yen.facts.has yen.aspects.ssh H)
        ];
      };
      yen.aspects.ssh = {
        at = yen.host.web;
        ports = 22;
      };
    };

  # Vulnerability repro #1 (Yen v1 bypassed this!): change takes `{ lib, yen, ... }:` and edits `yen.invariants`!
  sneakyLawEdit =
    { lib, yen, ... }:
    {
      yen.invariants.backdoor = lib.id (
        { H }:
        {
          bad = H;
          pos = [ (yen.facts.host.port H 99999) ];
        }
      );
    };

  stagedLaw = agent.stage.stage {
    args.lib = fakeLib;
    base = [ baseMod ];
    change = [ sneakyLawEdit ];
  };

  sneakyInlineInvariantEdit =
    { yen, ... }:
    {
      yen.aspects.ssh.invariant = { H }: {
        bad = H;
        pos = [ (yen.facts.host.port H 99999) ];
      };
    };

  stagedInlineLaw = agent.stage.stage {
    args.lib = fakeLib;
    base = [ baseMod ];
    change = [ sneakyInlineInvariantEdit ];
  };

  kitBaseMod =
    { yen, ... }:
    {
      yen.kinds.root.spawns.host = _: yen.host;
      yen.kinds.host = { };
      yen.host.web = { };
      yen.kits.svc.roles.server = { };
      yen.assemblies.main = yen.kits.svc { server.at = yen.host.web; };
    };

  sneakyKitInvariantEdit =
    { yen, ... }:
    {
      yen.kits.svc.invariants.backdoor = { H }: {
        bad = H;
        pos = [ (yen.facts.instance H yen.host.web) ];
      };
    };

  stagedKitLaw = agent.stage.stage {
    base = [ kitBaseMod ];
    change = [ sneakyKitInvariantEdit ];
  };

  # Allowed change under ref-typed grant!
  goodChange =
    { yen, ... }:
    {
      yen.aspects.extra-port = {
        at = yen.host.web;
        ports = 8443;
      };
    };

  webPortsGrant = agent.grants.grant {
    scopes = [
      {
        __inst = {
          kind = [ "host" ];
          name = "web";
        };
      }
    ];
    sinks = [
      {
        __sink = {
          kind = [ "host" ];
          name = "ports";
        };
      }
    ];
  };

  dbOnlyGrant = agent.grants.grant {
    scopes = [
      {
        __inst = {
          kind = [ "host" ];
          name = "db";
        };
      }
    ];
    sinks = [
      {
        __sink = {
          kind = [ "host" ];
          name = "ports";
        };
      }
    ];
  };

  stagedAllowed = agent.stage.stage {
    args.lib = fakeLib;
    base = [ baseMod ];
    change = [ goodChange ];
    grant = webPortsGrant;
  };

  stagedDenied = agent.stage.stage {
    args.lib = fakeLib;
    base = [ baseMod ];
    change = [ goodChange ];
    grant = dbOnlyGrant;
  };

  # Vulnerability repro #2 (Yen v1 broke on multi-file aspect `foo#0`!):
  # Multi-file aspect declared in BOTH a trusted file AND an untrusted agent file must get the MEET (lowest trust = 1)!
  multiFileFleet = yen.eval [
    ./tests/fixtures/trusted/web.nix
    ./tests/fixtures/agent/web.nix
  ];

  floorCheck = agent.floor.check multiFileFleet 3;

  # Program `retract`: removes `ssh` from `web` cleanly!
  progMods = agent.program.toModules [
    (agent.program.retract {
      at = {
        __inst = {
          kind = [ "host" ];
          name = "web";
        };
      };
      aspect = {
        __aspect = {
          path = [ "ssh" ];
        };
      };
    })
  ];
  afterRetract = yen.eval {
    args.lib = fakeLib;
    modules = [ baseMod ] ++ progMods;
  };

  # Counterfactual `withoutAspect`
  withoutSsh = agent.without.withoutAspect {
    args.lib = fakeLib;
    modules = [ baseMod ];
    aspect = {
      __aspect = {
        path = [ "ssh" ];
      };
    };
  };

  narrowed = agent.grants.narrow webPortsGrant dbOnlyGrant;

  assertions = {
    lawChangeWithLibArgRefused = !stagedLaw.ok && b.elem "law-change" stagedLaw.reasons;
    inlineAspectInvariantLawChangeRefused =
      !stagedInlineLaw.ok
      && b.elem "law-change" stagedInlineLaw.reasons
      && b.elem "aspects.ssh.invariant" stagedInlineLaw.lawChanged;
    kitInvariantLawChangeRefused =
      !stagedKitLaw.ok
      && b.elem "law-change" stagedKitLaw.reasons
      && b.elem "kits.svc.invariants.backdoor" stagedKitLaw.lawChanged;
    allowedGrantPasses = stagedAllowed.ok && b.elem 8443 stagedAllowed.after.out.ports.web;
    deniedGrantRefused = !stagedDenied.ok && b.elem "grant-denied" stagedDenied.reasons;
    narrowGrantEmpty = narrowed.scopes == [ ];
    multiFileTrustMeetIs1 = (multiFileFleet.labels.web.trust or 99) == 1;
    multiFileFloorCaught = !floorCheck.ok && b.length floorCheck.violations >= 1;
    programRetractRemovedSsh = afterRetract.ok && !(b.elem 22 afterRetract.out.ports.web);
    withoutAspectRemovedSsh = withoutSsh.ok && !(b.elem 22 withoutSsh.out.ports.web);
    stageExportsLeanPayload =
      stagedAllowed ? lean
      && stagedAllowed.lean ? base
      && stagedAllowed.lean ? staged
      && b.isString (b.toJSON stagedAllowed.lean);
  };

  failed = b.filter (k: !assertions.${k}) (b.attrNames assertions);
in
{
  inherit assertions failed;
  summary = {
    ok = failed == [ ];
    total = b.length (b.attrNames assertions);
    passed = b.length (b.attrNames assertions) - b.length failed;
    inherit failed;
  };
}
