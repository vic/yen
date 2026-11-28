# First-class `yen.kits` & `yen.assemblies` tests:
# - Zero per-fleet boilerplate, callable kit refs, role refs in `at` & Datalog `has`
# - Assembly-isolated typed `exports` & `peers.<role>.{all,one,maybe}`
# - Recursive `parts` composition, `role-cardinality`, `unknown-role`, `kit-cycle`
self:
let
  b = builtins;
  inherit (self.tests._shared)
    yen
    eq
    yes
    no
    hasCode
    ;

  fleet = yen.eval (
    {
      yen,
      types,
      reduce,
      ...
    }:
    {
      yen.kinds.root.spawns.host = _: yen.host;
      yen.kinds.host = {
        fields.addr = types.str;
        sinks.jobs = {
          reduce = reduce.merge;
          into.out = { host, jobs, ... }: { jobs.${host.name} = jobs; };
        };
        sinks.sshd = {
          reduce = reduce.set;
          into.out = { host, sshd, ... }: { sshd.${host.name} = sshd; };
        };
      };

      yen.host.nas1.addr = "10.0.0.10";
      yen.host.nas2.addr = "10.0.0.20";
      yen.host.web.addr = "10.0.0.30";

      # Kit 1: sshd
      yen.kits.sshd.roles.server = {
        min = 1;
        sshd = "enabled";
      };

      # Kit 2: borg (composes `sshd` via `parts` + typed settings + typed isolated exports!)
      yen.kits.borg = {
        roles = {
          server = {
            min = 1;
            max = 1;
            exports.repo = types.str;
            emit = { host, ... }: {
              exports.repo = "borg@${host.addr}";
            };
          };
          client = {
            settings.startAt = types.opt types.str "daily";
            jobs =
              {
                host,
                settings,
                assembly,
                peers,
                ...
              }:
              {
                ${assembly.name} = {
                  repo = "${peers.server.one.exports.repo}:/srv/${host.name}";
                  inherit (settings) startAt;
                };
              };
          };
        };
        parts = { roles, ... }: {
          sshd = yen.kits.sshd {
            server.at = roles.server.at;
          };
        };
      };

      # Two independent assemblies of `borg` on overlapping hosts -> exports MUST stay isolated!
      yen.assemblies.daily = yen.kits.borg {
        server.at = yen.host.nas1;
        client = {
          at = yen.host.web;
          settings.startAt = "02:00";
        };
      };
      yen.assemblies.offsite = yen.kits.borg {
        server.at = yen.host.nas2;
        client.at = yen.host.web;
      };

      # Invariant referencing kit role REF (`yen.kits.borg.roles.server`) with ZERO strings!
      yen.invariants.server-has-sshd = { M, H }: {
        bad = H;
        pos = [
          (yen.facts.kind yen.kinds.host H)
          (yen.facts.parent M H)
          (yen.facts.has yen.kits.borg.roles.server M)
        ];
        neg = [ (yen.facts.has yen.kits.sshd.roles.server H) ];
      };
    }
  );

  # Cardinality violation (`min = 1, max = 1`, got 2 servers)
  badCard = yen.eval (
    { yen, ... }:
    {
      yen.kinds.root.spawns.host = _: yen.host;
      yen.kinds.host = { };
      yen.host.a = { };
      yen.host.b = { };
      yen.kits.oneServer.roles.server = {
        min = 1;
        max = 1;
      };
      yen.assemblies.bad = yen.kits.oneServer { server.at = yen.kinds.host; };
    }
  );

  # Unknown role name caught
  badRole = yen.eval (
    { yen, ... }:
    {
      yen.kits.k.roles.server = { };
      yen.assemblies.bad = yen.kits.k { servr.at = yen.kinds.root; };
    }
  );

  # Kit `parts` cycle caught
  kitCycle = yen.eval (
    { yen, ... }:
    {
      yen.kits.a = {
        roles.r = { };
        parts = _: { p = yen.kits.b { r.at = yen.kinds.root; }; };
      };
      yen.kits.b = {
        roles.r = { };
        parts = _: { p = yen.kits.a { r.at = yen.kinds.root; }; };
      };
      yen.assemblies.loop = yen.kits.a { r.at = yen.kinds.root; };
    }
  );
in
{
  fleet-ok = yes fleet.ok;
  isolated-exports-both-assemblies = eq fleet.out.jobs.web {
    daily = {
      repo = "borg@10.0.0.10:/srv/web";
      startAt = "02:00";
    };
    offsite = {
      repo = "borg@10.0.0.20:/srv/web";
      startAt = "daily";
    };
  };
  parts-activated-sshd-on-both-servers = eq fleet.out.sshd {
    nas1 = [ "enabled" ];
    nas2 = [ "enabled" ];
  };
  role-invariant-passed = yes fleet.check.ok;
  member-scopes-in-result-scopes = yes (
    b.any (s: s.id == "host:nas1/_member:daily.server" && s.kind == [ "_member" ]) fleet.scopes
  );
  cardinality-caught = yes (hasCode badCard "role-cardinality");
  unknown-role-caught = yes (hasCode badRole "unknown-role");
  kit-cycle-caught = yes (hasCode kitCycle "kit-cycle");
}
