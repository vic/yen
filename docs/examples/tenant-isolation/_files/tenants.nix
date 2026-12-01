# Tenants share one host. Middleware on the `tenant` kind decides what a tenant's aspects may emit, see, and read.
{ yen, ... }:
let
  b = builtins;
  # Tenants may only open ports from 10000 up; a rule with a lower port is dropped.
  highPortsOnly = yen.cycle.filterSink yen.kinds.host.sinks.firewall (
    _: rule: b.all (p: p >= 10000) rule.tcp
  );
in
{
  yen.kinds.host = {
    spawns.tenant = yen.pointing yen.kinds.tenant.fields.on yen.tenant;
    sinks = {
      nixos = {
        reduce = yen.reduce.list;
        into.out = { host, nixos, ... }: { nixos.${host.name} = nixos; };
      };
      firewall = {
        reduce = yen.reduce.list;
        into.out = { host, firewall, ... }: { firewall.${host.name} = firewall; };
      };
      # Keep provenance: who emitted each record, and from which aspect.
      audit = {
        reduce = yen.reduce.elements;
        into.out =
          { host, audit, ... }:
          {
            audit.${host.name} = map (r: "${r.value.event} (${r.origin})") audit;
          };
      };
      notices = {
        reduce = yen.reduce.list;
        allowOrphan = true;
      };
    };
  };
  yen.kinds.root.spawns.host = _: yen.host;

  yen.kinds.tenant = {
    fields = {
      on = yen.kinds.host;
      billingEmail = yen.types.str;
    };
    sinks.status = {
      reduce = yen.reduce.merge;
      into.out = { tenant, status, ... }: { status.${tenant.name} = status; };
    };
    intercept = [
      # Only firewall rules, audit records, and outputs leave a tenant. A tenant never changes the host NixOS.
      (yen.cycle.wall [
        yen.kinds.host.sinks.firewall
        yen.kinds.host.sinks.audit
        yen.kinds.root.sinks.out
      ])
      highPortsOnly
      # Every element that leaves a tenant names the tenant in its provenance.
      (yen.cycle.onBoundary (
        { scope }: elem: elem // { origin = "tenant ${scope.name}, ${elem.origin}"; }
      ))
      # Tenants may list their neighbours, but only by name.
      (yen.cycle.interceptTree {
        onResponse = _: ans: if b.isList ans then map (t: t.name) ans else ans;
      })
      # Tenants read the host notices without the ones meant for operators.
      (yen.cycle.isolateSource yen.kinds.host.sinks.notices (ns: b.filter (n: !n.internal) ns))
    ];
  };

  yen.host.shared = { };
  yen.tenant.acme = {
    on = yen.host.shared;
    billingEmail = "billing@acme.example";
  };
  yen.tenant.globex = {
    on = yen.host.shared;
    billingEmail = "ap@globex.example";
  };

  # ── Written by operators ──
  yen.aspects.operator-notices = {
    at = yen.kinds.host;
    notices = yen.many [
      {
        text = "maintenance on Sunday 02:00";
        internal = false;
      }
      {
        text = "disk 3 reports SMART errors";
        internal = true;
      }
    ];
  };
  # A library aspect, wrapped so that it also leaves an audit record.
  yen.aspects.ssh-hardening = {
    at = yen.kinds.host;
    nixos.services.openssh.settings.PasswordAuthentication = false;
    wrap = [
      (yen.cycle.wrap {
        after = sinks: sinks // { audit.event = "ssh-hardening applied"; };
      })
    ];
  };

  # ── Written by tenants ──
  yen.aspects.acme-app = {
    at = yen.tenant.acme;
    firewall.tcp = [ 10443 ];
    nixos.services.openssh.enable = false;
    emit = [ (yen.emit yen.kinds.host.sinks.audit { event = "acme deployed v7"; }) ];
  };
  yen.aspects.globex-app = {
    at = yen.tenant.globex;
    firewall = yen.many [
      { tcp = [ 10080 ]; }
      { tcp = [ 22 ]; }
    ];
  };
  yen.aspects.status-page = {
    at = yen.kinds.tenant;
    cycle =
      { tree, notices, ... }:
      {
        tree = [ { instances = yen.kinds.tenant; } ];
        status = {
          neighbours = tree.select { instances = yen.kinds.tenant; };
          notices = map (n: n.text) notices;
        };
      };
  };

  # Test the port policy on its own: apply it to a component that emits two rules.
  yen.queries.high-ports-only.answer =
    _:
    (yen.cycle.apply highPortsOnly (_: {
      firewall = yen.many [
        { tcp = [ 10080 ]; }
        { tcp = [ 22 ]; }
      ];
    }) { }).firewall;
}
