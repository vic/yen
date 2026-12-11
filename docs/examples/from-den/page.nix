# Adoption: Side-by-side translation guide for users coming from Den.
{
  yen,
  yenPkg,
  std,
  ...
}:
let
  b = builtins;
  d = yen.helpers.docs;
  res = yenPkg.eval {
    args = {
      inherit std;
    };
    modules = [
      ./_files
      d.stdOut
      (
        { yen, ... }:
        {
          yen.kinds.host.sinks.firewall.into.out =
            { host, firewall, ... }:
            {
              firewall.${host.name} = b.concatMap (r: r.tcp or [ ]) firewall;
            };
        }
      )
    ];
  };
in
{
  yen.page.from-den = {
    title = "Coming From Den";
    section = yen.section.migrate;
    target = "docs/from-den.md";
    order = 20;
    summary = "Map Den concepts (`schema`, `hosts`, `homes`, `ctx`, `provides`, batteries) straight onto Yen and `std.modules.all`.";
    checks = {
      eval-ok = res.ok;
      user-opened-host-port-and-set-fish =
        res.out.firewall.laptop == [ 8080 ]
        && res.out.hm.laptop.alice.programs.fish.enable
        && res.out.hm.laptop.alice.programs.git.enable;
      standalone-home-got-git = res.out.home."alice@laptop".programs.git.enable;
    };
    body = ''
      If you already use Den, Yen keeps the same aspect-oriented model while replacing string-keyed conventions and manual `ctx` pipelines with checked references, whole-fleet Datalog verification, and ${d.cyclejs}-style sinks.

      ${d.table
        [ "Den concept" "Yen equivalent" ]
        [
          [
            "`den.schema.host`, `user`, `home`"
            "${d.std.modules.machines} (included in ${d.std.modules.all})"
          ]
          [
            "`den.hosts.<sys>.<name>` / `den.homes`"
            "`yen.host.<name>`, `yen.mac.<name>`, `yen.home.<name>`"
          ]
          [
            "`den.aspects.<name>` + `includes`"
            "`yen.aspects.<name>` with `at`, `use`, `set`, `drop`, and `on.<kind>`"
          ]
          [
            "`ctx` pipeline / `provides`"
            "`cycle` components + `yen.cycle.*` middleware (`redirect`, `isolateSink`)"
          ]
          [
            "`den.aspects.<name>.nixos` / `homeManager`"
            "Sinks (`nixos`, `darwin`, `hm`, `os`, `firewall`, `unfree`, `persist`)"
          ]
          [
            "Standalone home isolation"
            "`yen.cycle.block [ ... ]` on `yen.kinds.home.intercept` (built into `std`)"
          ]
          [
            "`import-tree`"
            "Not needed — `yen.eval ./modules` and `yen.mkFlake` walk folders natively"
          ]
          [
            "Parametric batteries"
            "`yen.kits.<name>` + `yen.assemblies.<name>` + [`std.kits.*`](${d.src "std/kits/"})"
          ]
        ]
      }

      ## A familiar host + user + standalone home pattern in Yen

      ${d.file ./_files/fleet.nix "modules/fleet.nix"}

      ${d.file ./_files/aspects.nix "modules/aspects.nix"}

      Notice `dev-shell` on `yen.user.alice` opens TCP `8080` upward on `laptop` while configuring Fish in Home Manager, and `git-defaults` serves both embedded and standalone Home Manager:

      ${d.output "nix eval .#firewall + .#hm + .#home" res.out}

      Next, see how to keep AI coding agents and CI bots inside strict permission boundaries in [Safe AI & CI Edits (`agent/`)](/migrate/agent-governance/).
    '';
  };
}
