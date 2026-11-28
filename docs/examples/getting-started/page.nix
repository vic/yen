# Start: Getting started with NixOS and Home Manager in three small files.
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
  yen.page.getting-started = {
    title = "Getting Started";
    section = yen.section.start;
    target = "docs/getting-started.md";
    order = 20;
    badge = "start here";
    summary = "Configure a NixOS host and Home Manager user in three small files with automatic directory loading.";
    checks = {
      eval-ok = res.ok;
      laptop-has-alice-and-ssh =
        res.out.nixos.laptop.services.openssh.enable && res.out.nixos.laptop.users.users.alice.isNormalUser;
      alice-hm-got-email = res.out.hm.laptop.alice.programs.git.userEmail == "alice@example.org";
      vps-has-no-alice = !(res.out.nixos.vps ? users);
    };
    body = ''
      Start with three small files inside a `modules/` folder.
      You do not need an importer library.
      Passing `./modules` directly to `yen.eval` or `yen.mkFlake` loads every `*.nix` file recursively and skips `_`-prefixed paths.

      First, declare `host` and `user` kinds with `nixos` and `hm` sinks.
      (In real fleets, `std.modules.machines` gives you this schema out of the box.)

      ${d.file ./_files/fleet.nix "modules/fleet.nix"}

      Next, declare your machines and users.

      ${d.file ./_files/hosts.nix "modules/hosts.nix"}

      Now add features as aspects.
      Notice `alice-home` declares both the NixOS account (`users.users.alice`) and Alice's Home Manager Git email in one place.
      It only lands on `laptop` where Alice actually exists.

      ${d.file ./_files/aspects.nix "modules/aspects.nix"}

      Expose `./modules` from `flake.nix` using `inputs.yen.mkFlake { inherit inputs; } ./modules`.
      Every `yen.mkFlake` flake exports your build outputs at the flake root and a `.#yen` inspection handle for verification.
      Check the fleet and inspect its generated config from your shell:

      ${d.sh ''
        nix eval .#yen.ok
        nix eval --json .#yen.errors
        nix eval .#nixos
        nix eval .#hm
      ''}

      ${d.output "nix eval .#nixos + .#hm" res.out}

      ## Build and activate on NixOS

      Initialize the `minimal` template, verify the fleet, and switch your machine with `nixos-rebuild`:

      ${d.sh ''
        nix flake init -t github:vic/yen#minimal
        nix eval .#yen.ok
        sudo nixos-rebuild switch --flake .#laptop
      ''}

      Next, see cross-host service inference and fleet verification in [A Fleet on One Page](/start/one-page-fleet/).
    '';
  };
}
