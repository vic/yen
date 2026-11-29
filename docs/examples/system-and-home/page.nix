# Recipes: One feature spanning NixOS, embedded Home Manager, and walled standalone Home Manager via `std.modules.all`.
{
  yen,
  yenPkg,
  std,
  ...
}:
let
  d = yen.helpers.docs;
  res = yenPkg.eval {
    args = {
      inherit std;
    };
    modules = [
      ./_files
      d.stdOut
    ];
  };
in
{
  yen.page.system-and-home = {
    title = "One Feature for NixOS, Embedded HM & Standalone HM";
    section = yen.section.recipes;
    target = "docs/system-and-home.md";
    order = 20;
    summary = "Configure GDM on NixOS, `dconf` for embedded users, and share `osConfig` with standalone `home-manager` profiles from one clean file.";
    checks = {
      eval-ok = res.ok;
      desk-has-gdm = res.out.nixos.desk.services.xserver.displayManager.gdm.enable;
      embedded-user-got-dconf-and-osconfig =
        res.out.hm.desk.alice.dconf.enable
        && res.out.hm.desk.alice.programs.neovim.enable
        && res.out.hm.desk.alice.home.sessionVariables.EDITOR_HOST == "desk";
      standalone-home-read-osconfig =
        res.out.home."alice@desk".programs.neovim.enable
        && res.out.home."alice@desk".home.sessionVariables.EDITOR_HOST == "desk";
    };
    body = ''
      Desktop features almost always span the OS and the user session: GDM lives in NixOS, `dconf` lives in Home Manager, and your standalone `home-manager switch` profile still wants to know facts about the host it runs on (`osConfig`).

      Because ${d.std.modules.all} already defines `host`, `user`, `osConfig`, and walled `home`, you only write the feature itself:

      ${d.file ./_files/fleet.nix "modules/fleet.nix"}

      ${d.file ./_files/features.nix "modules/features.nix"}

      Inspect all three outputs — NixOS (`desk`), embedded Home Manager (`desk.alice`), and standalone Home Manager (`alice@desk`):

      ${d.output "nix eval .#nixos + .#hm + .#home" res.out}

      With ${d.std.lib.nixos}, ${d.std.lib.hmIntoHost}, and ${d.std.lib.homeManager} wired in `flake.nix`, deploy the host and standalone profile independently:

      ${d.sh ''
        sudo nixos-rebuild switch --flake .#desk
        home-manager switch --flake .#alice@desk
      ''}

      Next, see how to run MicroVM guests inside hosts and build cross-host peer meshes without infinite recursion in [MicroVMs, Containers & Peer Meshes](/recipes/guests-and-cross-host/).
    '';
  };
}
