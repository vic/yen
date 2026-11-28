# Migration: Translating Den concepts (`hosts`, `aspects`, `includes`/`provides`, batteries, quirks, walls) to Yen.
{
  yen,
  yenPkg,
  ...
}:
let
  d = yen.helpers.docs;
  res = yenPkg.eval ./_files;
in
{
  yen.page.from-den = {
    title = "From Den";
    section = yen.section.migrate;
    target = "docs/from-den.md";
    order = 20;
    summary = "Map Den hosts, aspects, `includes`/`provides`, batteries, quirks, and walls directly to Yen.";
    checks = {
      eval-ok = res.ok;
      host-opened-ssh-and-user-port =
        res.out.firewall.igloo == [
          22
          3000
        ];
      tux-got-fish = res.out.hm.igloo.tux.shell == "fish";
    };
    body = ''
      If you already know Den, Yen maps onto the same mental model with typed kinds, ref-only selectors, and bidirectional sinks.

      ${d.table
        [ "In Den" "In Yen" ]
        [
          [
            "`den.hosts.<sys>.<name>` / `den.homes`"
            "`yen.host.<name>` / `yen.mac.<name>` / `yen.home.<name>` (`std.modules.machines`)"
          ]
          [
            "`import-tree ./modules`"
            "Built in — pass `./modules` straight to `yen.mkFlake`"
          ]
          [
            "`den.aspects.<name>`"
            "`yen.aspects.<name>` with `at` selectors"
          ]
          [
            "`includes = [ ... ]`"
            "`use = [ yen.aspects.x ]` (and `drop` to opt out)"
          ]
          [
            "`provides.to-users`"
            "`on.user = { ... };` (or `on.user.use = [ ... ];`) / `at.under`"
          ]
          [
            "`den.batteries.*`"
            "`yen.kits` + `std` (`machines`, `resources`, `targets`, 9 kits)"
          ]
          [
            "`den.quirks` + pipes"
            "Typed sinks (e.g. `firewall`, `unfree`) + `${d.cyclejs}` `yen.cycle.*` middleware"
          ]
          [
            "Standalone home isolation"
            "`wall = true` + `passUp = [ yen.kinds.root.sinks.out ]`"
          ]
          [
            "Custom `den.classes` + `forward`"
            "Custom sinks with `into.<targetSink>` / `intoParent.<targetSink>`"
          ]
        ]
      }

      Here is how Den's `includes`, `provides.to-users`, and upward firewall quirk translate into two short Yen files:

      ${d.file ./_files/fleet.nix "modules/fleet.nix"}

      ${d.file ./_files/aspects.nix "modules/aspects.nix"}

      Verify the fleet and inspect the bubbled firewall ports and user shell with `nix eval`:

      ${d.sh ''
        nix eval .#yen.ok
        nix eval .#firewall
        nix eval .#hm
      ''}

      ${d.output "nix eval .#firewall + .#hm" res.out}

      Next, see how to stage and govern automated edits in [Agent Staging, Grants & Programs](/migrate/agent-governance/).
    '';
  };
}
