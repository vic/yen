# Recipes: Many NixOS hosts, one base, and hardware-driven config with zero string tags.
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
  yen.page.nixos-hosts-and-roles = {
    title = "Many Hosts & Data-Driven Roles";
    section = yen.section.recipes;
    target = "docs/nixos-hosts-and-roles.md";
    order = 10;
    summary = "Replace `mkHost` and `specialArgs` with typed host facts that activate real NixOS hardware and desktop modules.";
    checks = {
      eval-ok = res.ok;
      thinkpad-got-upower-and-niri =
        res.out.nixos.thinkpad.services.upower.enable && res.out.nixos.thinkpad.programs.niri.enable;
      tower-got-niri-only =
        res.out.nixos.tower.programs.niri.enable && !(res.out.nixos.tower.services ? upower);
      pi-got-extlinux =
        res.out.nixos.pi.boot.loader.generic-extlinux-compatible.enable && !(res.out.nixos.pi ? programs);
    };
    body = ''
      A multi-host NixOS repo often grows a tangled `mkHost` helper and a `specialArgs` attrset threaded into every module.
      In Yen, each host file only states concrete facts (`form`, `arch`, `gui`), and aspects attach real NixOS configuration wherever those facts hold.

      ${d.file ./_files/fleet.nix "modules/fleet.nix"}

      Notice no host file imports `upower`, `extlinux`, or `niri` by hand:

      ${d.file ./_files/roles.nix "modules/roles.nix"}

      Inspect the generated NixOS config for all three hosts with `nix eval .#nixos`:

      ${d.output "nix eval .#nixos" res.out.nixos}

      With `std.lib.nixos` wired in `flake.nix`, activate each machine directly:

      ${d.sh ''
        sudo nixos-rebuild switch --flake .#thinkpad
        sudo nixos-rebuild switch --flake .#tower
        sudo nixos-rebuild switch --flake .#pi
      ''}

      Next, see how one feature configures both a NixOS host and its Home Manager users in [System, Users, Homes & `osConfig`](/recipes/system-and-home/).
    '';
  };
}
