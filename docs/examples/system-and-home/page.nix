# Recipes: One feature spanning NixOS + Home Manager, walled standalone homes, and `osConfig`.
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
  yen.page.system-and-home = {
    title = "System, Users, Homes & `osConfig`";
    section = yen.section.recipes;
    target = "docs/system-and-home.md";
    order = 20;
    summary = "Configure a NixOS system and its Home Manager users in one feature, and share `osConfig` with standalone homes.";
    checks = {
      eval-ok = res.ok;
      desk-has-gdm = res.out.sys.desk == [ "gdm" ];
      embedded-user-got-dconf-and-osconfig =
        res.out.embeddedHm.desk.alice.dconf && res.out.embeddedHm.desk.alice.editorHost == "desk";
      standalone-home-read-osconfig = res.out.standaloneHm."alice@desk".editorHost == "desk";
    };
    body = ''
      Desktop features often need one setting on the OS and another in Home Manager (for example, GDM on NixOS and `dconf` in the user's home).
      At the same time, standalone `homeConfigurations` still want to know facts from the host they run on (`osConfig`).

      ${d.file ./_files/fleet.nix "modules/fleet.nix"}

      Notice how one `gnome` aspect uses `on.user` to activate `gnome-dconf` on child users.
      At the same time, `editor` targets both `user` and `home` and reads `osConfig` from the parent host:

      ${d.file ./_files/features.nix "modules/features.nix"}

      Inspect the system, embedded Home Manager, and standalone Home Manager outputs with `nix eval`:

      ${d.output "nix eval .#sys + .#embeddedHm + .#standaloneHm" res.out}

      With `std.modules.machines` and `std.lib`, deploy the NixOS system and standalone Home Manager separately:

      ${d.sh ''
        sudo nixos-rebuild switch --flake .#desk
        home-manager switch --flake .#alice@desk
      ''}

      `std.modules.machines` already declares `osConfig` on `place` and `wall = true` on `home`, so you get this pattern out of the box.
      Next, see guests and cross-host meshes in [Guests Inside Hosts & Cross-Host Mesh](/recipes/guests-and-cross-host/).
    '';
  };
}
