# Recipes: Many hosts, one base, and data-driven roles with zero string tags.
{
  yen,
  yenPkg,
  ...
}:
let
  b = builtins;
  d = yen.helpers.docs;
  res = yenPkg.eval ./_files;
in
{
  yen.page.nixos-hosts-and-roles = {
    title = "Many Hosts & Data-Driven Roles";
    section = yen.section.recipes;
    target = "docs/nixos-hosts-and-roles.md";
    order = 10;
    summary = "Replace `mkHost` and `specialArgs` with typed host facts and composable role aspects.";
    checks = {
      eval-ok = res.ok;
      thinkpad-portable-and-wayland =
        b.elem "upower" res.out.hosts.thinkpad && b.elem "wayland" res.out.hosts.thinkpad;
      tower-wayland-not-upower =
        b.elem "wayland" res.out.hosts.tower && !(b.elem "upower" res.out.hosts.tower);
      pi-arm-extlinux = b.elem "extlinux" res.out.hosts.pi && !(b.elem "wayland" res.out.hosts.pi);
    };
    body = ''
      A multi-host NixOS repo often grows a tangled `mkHost` helper and a `specialArgs` attrset passed into every module.
      In Yen, each host file only states facts about that machine, and role aspects attach features wherever those facts hold.

      ${d.file ./_files/fleet.nix "modules/fleet.nix"}

      Notice no host file lists `role-workstation` or `role-arm`.
      Aspects derive roles directly from host fields and compose with `at.all` and `at.not`:

      ${d.file ./_files/roles.nix "modules/roles.nix"}

      Evaluating both files produces:

      ${d.value res.out.hosts}

      Next, see how one feature configures both a NixOS host and its Home Manager users in [System, Users, Homes & `osConfig`](/recipes/system-and-home/).
    '';
  };
}
