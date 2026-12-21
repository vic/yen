# Two racks of hosts. Each placement rule below says where it applies, never which hosts by name.
{ yen, ... }:
{
  yen.kinds.env = { };
  yen.env.prod = { };
  yen.env.stage = { };
  yen.env.dev = { };

  yen.kinds.person = { };
  yen.person.ana = { };
  yen.person.bo = { };

  yen.kinds.rack = {
    fields.zone = yen.types.str;
    spawns.host = yen.pointing yen.kinds.host.fields.rack yen.host;
  };
  yen.kinds.host = {
    fields = {
      rack = yen.kinds.rack;
      env = yen.kinds.env;
      cores = yen.types.int;
      ramGb = yen.types.int;
      tags = yen.types.opt (yen.types.listOf yen.types.str) [ ];
      gpu = yen.types.maybe yen.types.str;
      retiredOn = yen.types.maybe yen.types.str;
      owner = yen.types.maybe yen.kinds.person;
      people = yen.types.opt (yen.types.listOf yen.kinds.person) [ ];
    };
    spawns.person =
      host:
      builtins.listToAttrs (
        map (p: {
          inherit (p) name;
          value = p;
        }) host.people
      );
  };
  yen.kinds.root.spawns.rack = _: yen.rack;

  yen.rack.eu1.zone = "eu-west";
  yen.rack.us1.zone = "us-east";

  yen.host.db-eu = {
    rack = yen.rack.eu1;
    env = yen.env.prod;
    cores = 32;
    ramGb = 256;
    tags = [ "storage" ];
  };
  yen.host.web-eu = {
    rack = yen.rack.eu1;
    env = yen.env.prod;
    cores = 8;
    ramGb = 32;
    tags = [ "edge" ];
    owner = yen.person.ana;
    people = [ yen.person.ana ];
  };
  yen.host.gpu-us = {
    rack = yen.rack.us1;
    env = yen.env.stage;
    cores = 64;
    ramGb = 512;
    gpu = "a100";
  };
  yen.host.old-us = {
    rack = yen.rack.us1;
    env = yen.env.dev;
    cores = 4;
    ramGb = 16;
    retiredOn = "2026-12-01";
    people = [ yen.person.bo ];
  };

  # ── Field matchers on the host itself ──
  yen.aspects.node-exporter.at = yen.at.kind yen.kinds.host;
  yen.aspects.big-builder.at = yen.kinds.host.where {
    cores = yen.at.gte 32;
    ramGb = yen.at.gt 128;
  };
  yen.aspects.zram.at = yen.kinds.host.where { ramGb = yen.at.lte 32; };
  yen.aspects.low-parallelism.at = yen.kinds.host.where { cores = yen.at.lt 8; };
  yen.aspects.debug-tools.at = yen.kinds.host.where { env = yen.at.neq yen.env.prod; };
  yen.aspects.paging.at = yen.kinds.host.where {
    env = yen.at.oneOf [
      yen.env.prod
      yen.env.stage
    ];
  };
  yen.aspects.caddy.at = yen.kinds.host.where { tags = yen.at.contains "edge"; };
  yen.aspects.pg-tuning.at = yen.at.all [
    (yen.at.kind yen.kinds.host)
    (yen.at.where { name = yen.at.matches "db-.*"; })
  ];
  yen.aspects.login-shells.at = yen.kinds.host.where { people = yen.at.nonEmpty; };
  yen.aspects.backups.at = yen.kinds.host.where { retiredOn = yen.at.isNull; };
  yen.aspects.memory-heavy.at = yen.at.all [
    (yen.at.kind yen.kinds.host)
    (yen.at.pred "at least 8 GB per core" (h: h.ramGb >= 8 * h.cores))
  ];

  # ── Position in the tree ──
  yen.aspects.gpu-power-budget.at = yen.at.all [
    (yen.at.kind yen.kinds.rack)
    (yen.at.has (yen.kinds.host.where { gpu = yen.at.exists; }))
  ];
  yen.aspects.rack-is-prod-only.at = yen.at.all [
    (yen.at.kind yen.kinds.rack)
    (yen.at.child (yen.kinds.host.where { env = yen.env.prod; }))
  ];
  yen.aspects.local-db-route.at = yen.at.all [
    (yen.at.kind yen.kinds.host)
    (yen.at.sibling (yen.kinds.host.where { tags = yen.at.contains "storage"; }))
  ];
  yen.aspects.eu-data-rules.at = yen.at.all [
    (yen.at.kind yen.kinds.person)
    (yen.at.under (yen.kinds.rack.where { zone = "eu-west"; }))
  ];
  yen.aspects.retired-host-notice.at = yen.at.all [
    (yen.at.kind yen.kinds.person)
    (yen.at.parent (yen.kinds.host.where { retiredOn = yen.at.exists; }))
  ];
  yen.aspects.prod-shell.at = yen.at.all [
    (yen.at.kind yen.kinds.person)
    (yen.at.nearest yen.kinds.host (yen.kinds.host.where { env = yen.env.prod; }))
  ];
  # `self` is the person being tested: the host they are on names them as `owner`.
  yen.aspects.owner-sudo.at = {
    kind = yen.kinds.person;
    parent = yen.kinds.host.where { owner = yen.at.self; };
  };
  # Method chaining on instance refs: same as `yen.at.all [ yen.person.ana (yen.at.parent yen.host.web-eu) ]`.
  yen.aspects.ana-on-web.at = yen.person.ana.parent yen.host.web-eu;
}
