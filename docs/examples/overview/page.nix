# Start: Overview — Yen in four words using real NixOS and Home Manager config.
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
  yen.page.overview = {
    title = "Overview";
    section = yen.section.start;
    target = "docs/overview.md";
    order = 10;
    summary = "See how Yen changes NixOS and Home Manager configuration using four words: kinds, scopes, aspects, and sinks.";
    checks = {
      eval-ok = res.ok;
      laptop-got-bluetooth-and-ssh =
        res.out.nixos.laptop.services.openssh.enable && res.out.nixos.laptop.hardware.bluetooth.enable;
      server-got-ssh-only =
        res.out.nixos.server.services.openssh.enable && !(res.out.nixos.server ? hardware);
      alice-got-git-and-neovim =
        res.out.hm.laptop.alice.programs.git.enable && res.out.hm.laptop.alice.programs.neovim.enable;
    };
    body = ''
      Most NixOS repositories drown in `mkHost` helpers, `specialArgs`, and repeated `mkIf` blocks.
      Yen replaces that glue with four plain words.

      1. **Kinds** describe the shapes of things in your fleet (`host`, `mac`, `user`, `service`).
      2. **Scopes** form the tree of active placements created by `spawns` (`host:laptop/user:alice`).
      3. **Aspects** attach NixOS, Home Manager, Kubernetes, or Terraform config wherever `at` holds.
      4. **Sinks** collect config emitted by aspects and reduce it cleanly into outputs.

      Here is a small NixOS and Home Manager fleet with two hosts and one user.

      ${d.file ./_files/fleet.nix "modules/fleet.nix"}

      Now add two aspects in a second file.
      One aspect configures every host with SSH and its hostname.
      The other enables Bluetooth on `laptop` and configures Git and Neovim for every user on that laptop.

      ${d.file ./_files/aspects.nix "modules/aspects.nix"}

      Verify the fleet and inspect the generated NixOS and Home Manager config with `nix eval`:

      ${d.sh ''
        nix eval .#yen.ok
        nix eval .#nixos
        nix eval .#hm
      ''}

      ${d.output "nix eval .#nixos + .#hm" res.out}

      With `std.lib.nixos` wired in `flake.nix`, activate any host with `sudo nixos-rebuild switch --flake .#laptop`.

      ## Why those four words unlock fleet-wide config

      - **Typed refs replace string names.** `yen.host.laptop` and `yen.user.alice` are checked references, so typos fail right away.
      - **Rules work across hosts.** `at` and `yen.invariants` use ${d.tupu}-inspired Datalog so services and checks reason across the whole fleet.
      - **Sinks compose both ways.** Sinks follow ${d.cyclejs} dataflow, letting users request host daemons upward and react to host state downward.

      Next, build a multi-file fleet in [Getting Started](/start/getting-started/).
    '';
  };
}
