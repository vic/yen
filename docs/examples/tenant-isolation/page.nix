# Behavior: tenants on a shared host, isolated by `yen.cycle` middleware on the `tenant` kind.
{
  yen,
  yenPkg,
  ...
}:
let
  d = yen.helpers.docs;
  res = yenPkg.eval ./_files/tenants.nix;
  inherit (res.out) status;
in
{
  yen.page.tenant-isolation = {
    title = "Tenants on a Shared Host";
    section = yen.section.behavior;
    target = "docs/tenant-isolation.md";
    order = 45;
    summary = "Let tenants write their own aspects on a shared host, and decide in one place what they may emit, see, and read.";
    checks = {
      eval-ok = res.ok;
      tenants-never-change-host-nixos =
        res.out.nixos.shared == [
          { services.openssh.settings.PasswordAuthentication = false; }
        ];
      low-ports-are-dropped =
        res.out.firewall.shared == [
          { tcp = [ 10443 ]; }
          { tcp = [ 10080 ]; }
        ];
      audit-names-the-tenant-and-the-wrapped-aspect =
        res.out.audit.shared == [
          "ssh-hardening applied (aspect:ssh-hardening)"
          "acme deployed v7 (tenant acme, aspect:acme-app)"
        ];
      neighbours-by-name-and-public-notices-only =
        status == {
          acme = {
            neighbours = [
              "acme"
              "globex"
            ];
            notices = [ "maintenance on Sunday 02:00" ];
          };
          globex = status.acme;
        };
      policy-tested-without-a-fleet = res.ask.high-ports-only { } == yenPkg.many [ { tcp = [ 10080 ]; } ];
    };
    body = ''
      Two companies rent space on one host.
      Each writes its own aspects at its `tenant`, and the operators write aspects at the `host`.
      The `intercept` list on the `tenant` kind applies to every aspect at or below a tenant, so the rules live in one place and no tenant aspect has to follow them by convention.

      ${d.file ./_files/tenants.nix "modules/tenants.nix"}

      ## What leaves a tenant

      `yen.cycle.wall` lets only the listed sinks cross the tenant boundary, so `acme-app` cannot disable SSH on the host.
      `yen.cycle.filterSink` drops each firewall rule with a port below `10000`; `yen.many` sends two rules from `globex-app`, and only one survives.
      `yen.cycle.onBoundary` sees every element that crosses, and here adds the tenant to its provenance.
      `audit` keeps that provenance because it reduces with `yen.reduce.elements`, and `yen.emit` writes to it by ref:

      ${d.output "nix eval .#nixos.shared .#firewall.shared .#audit.shared" {
        inherit (res.out) nixos firewall audit;
      }}

      `yen.cycle.wrap` works on one aspect instead of a kind: the library aspect `ssh-hardening` is wrapped so that it also writes an audit record, without editing it.

      ## What a tenant sees and reads

      `yen.cycle.interceptTree` rewrites answers to `tree.select`, so tenants can list their neighbours but get only names, never `billingEmail`.
      `yen.cycle.isolateSource` changes what a tenant reads from a sink: the operators' internal notice about a failing disk never reaches a tenant's status page.

      ${d.output "nix eval .#status" status}

      ## Test a policy without a fleet

      `yen.cycle.apply` runs middleware around any component, so a policy can be checked on its own, here from a stored query:

      ${d.output "nix eval .#yen.ask.high-ports-only" (res.ask.high-ports-only { })}

      Next, see how kits package roles that run on many machines in [Kits & Assemblies](/std/kits-and-assemblies/).
    '';
  };
}
