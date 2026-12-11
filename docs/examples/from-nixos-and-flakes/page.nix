# Adoption: Real before-and-after migration moving NixOS options out of configuration.nix into Yen.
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
      ./_files/migrated.nix
      d.stdOut
    ];
  };
  laptop = res.out.nixos.laptop;
  server = res.out.nixos.server;
in
{
  yen.page.from-nixos-and-flakes = {
    title = "Adopting Yen Incrementally";
    section = yen.section.migrate;
    target = "docs/from-nixos-and-flakes.md";
    order = 10;
    summary = "Move real NixOS options out of configuration.nix into Yen step by step without rewriting your flake.";
    checks = {
      eval-ok = res.ok;
      target-module-ready-for-existing-flake = res.targets.host.laptop ? module;
      laptop-matches-original-configuration =
        laptop.networking.hostName == "laptop"
        && laptop.time.timeZone == "UTC"
        && laptop.services.openssh.enable
        && laptop.networking.firewall.allowedTCPPorts == [ 22 ]
        && laptop.users.users.alice.isNormalUser
        && laptop.users.users.alice.extraGroups == [ "wheel" ]
        &&
          laptop.environment.systemPackages == [
            "pkgs.git"
            "pkgs.curl"
          ]
        && laptop.system.stateVersion == "25.05";
      second-host-inherited-everything =
        server.networking.hostName == "server"
        && server.services.openssh.enable
        && server.users.users.alice.isNormalUser;
    };
    body = ''
      You do **not** need a big-bang rewrite to move an existing NixOS flake to Yen.
      Keep your current `configuration.nix` and `nixosConfigurations` working, move options over one feature at a time, and verify the resulting NixOS config matches byte-for-byte.

      ## Before: a standard NixOS `configuration.nix`

      Suppose you currently build `laptop` from a typical `configuration.nix`:

      ${d.file ./_files/_before-configuration.nix "configuration.nix (before)"}

      ## Step 1: Plug Yen into your existing `flake.nix`

      Add Yen to `flake.nix` and include `fleet.targets.host.laptop.module` right next to `./configuration.nix`.
      Everything still builds through your existing `nixpkgs.lib.nixosSystem` call:

      ${d.fileLang "nix" ./_files/_legacy-flake.txt "flake.nix (transitional)"}

      ## Step 2: Move options out of `configuration.nix` into Yen aspects

      Delete the sections you move from `configuration.nix` and place them in `modules/migrated.nix`.
      Notice how every option (`networking.hostName`, `time.timeZone`, `services.openssh`, `networking.firewall`, `users.users.alice`, `environment.systemPackages`, `system.stateVersion`) is standard NixOS — and adding `server` immediately reuses all of it:

      ${d.file ./_files/migrated.nix "modules/migrated.nix"}

      Inspect the exact NixOS configuration Yen builds for both `laptop` and `server`:

      ${d.output "nix eval .#nixos" res.out.nixos}

      ## Step 3: Verify identical derivations, then retire `configuration.nix`

      Before switching, check that the NixOS system derivation path matches (or inspect the diff with `nix store diff-closures`):

      ${d.sh ''
        nix eval --raw .#nixosConfigurations.laptop.config.system.build.toplevel.drvPath
        sudo nixos-rebuild switch --flake .#laptop
      ''}

      Once `configuration.nix` is empty, import ${d.std.modules.nixos} (or wire ${d.std.lib.nixos} explicitly) and hand `flake.nix` directly to `yen.mkFlake`:

      ${d.fileLang "nix" ./_files/_migrated-flake.txt "modules/outputs.nix + flake.nix (final)"}

      Next, if you are coming from Den, see the 1:1 mapping in [Coming From Den](/migrate/from-den/).
    '';
  };
}
