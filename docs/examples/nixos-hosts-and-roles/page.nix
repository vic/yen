# Recipes: Scaling NixOS features across laptops, desktops, servers, and GPUs with checked refs.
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
  yen.page.nixos-hosts-and-roles = {
    title = "Scaling Across Hardware & Form Factors";
    section = yen.section.recipes;
    target = "docs/nixos-hosts-and-roles.md";
    order = 10;
    summary = "Turn laptops, desktops, and servers into plain data records so power, audio, GPU, and SSH features attach automatically with zero typo risk.";
    checks = {
      eval-ok = res.ok;
      thinkpad-got-tlp-and-pipewire =
        res.out.nixos.thinkpad.services.tlp.enable && res.out.nixos.thinkpad.services.pipewire.enable;
      rig-got-nvidia-and-pipewire =
        res.out.nixos.rig.services.xserver.videoDrivers == [ "nvidia" ]
        && res.out.nixos.rig.services.pipewire.enable;
      nas-got-ssh-only =
        res.out.nixos.nas.services.openssh.enable && !(res.out.nixos.nas.services ? pipewire);
    };
    body = ''
      In a hand-rolled NixOS config, adding a new laptop means copying a host file, remembering to import `tlp.nix`, `pipewire.nix`, and `intel.nix`, and praying you did not mistype a string tag like `form = "lpatop"`.

      With Yen, each machine is just three lines of typed data, and every hardware or role feature targets the checked refs it cares about.

      ${d.file ./_files/fleet.nix "modules/fleet.nix"}

      ${d.file ./_files/roles.nix "modules/roles.nix"}

      Add a fourth laptop later and it immediately inherits `tlp`, `networkmanager`, and `pipewire` without editing a single feature file:

      ${d.output "nix eval .#nixos" res.out.nixos}

      Activate any machine with standard `nixos-rebuild`:

      ${d.sh ''
        nix eval .#yen.ok
        sudo nixos-rebuild switch --flake .#thinkpad
      ''}

      Next, span NixOS, embedded Home Manager, and standalone Home Manager in one feature in [One Feature for NixOS, Embedded HM & Standalone HM](/recipes/system-and-home/).
    '';
  };
}
