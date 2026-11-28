# Behavior: Bidirectional NixOS/HM composition and walled standalone `home` isolation.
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
  yen.page.bidirectional-composition = {
    title = "Bidirectional Composition & Walls";
    section = yen.section.behavior;
    target = "docs/bidirectional-composition.md";
    order = 40;
    summary = "Let Home Manager users request host daemons upward, react to host services downward, and wall off standalone homes.";
    checks = {
      eval-ok = res.ok;
      host-enabled-docker-without-root-login =
        res.out.nixos.dev.virtualisation.docker.enable && !(res.out.nixos.dev ? services);
      user-reacted-with-alias = res.out.embeddedHm.dev.vic.programs.zsh.shellAliases.d == "docker";
      standalone-home-got-git = res.out.standaloneHm."vic@dev".programs.git.enable;
    };
    body = ''
      Most configuration tools only push values top-down.
      Because Yen runs sinks in a lazy ${d.cyclejs} fixpoint, users and hosts can negotiate configuration in both directions:

      1. **Upward:** user `vic` asks its parent host `dev` for Docker (`services = "docker"`), enabling `virtualisation.docker.enable = true`.
      2. **Downward:** `docker-alias` reads `sinks.services` from the host and adds `programs.zsh.shellAliases.d = "docker"` automatically.
      3. **Walled boundaries:** `wall = true` on standalone `home` blocks `PermitRootLogin = "yes"` from leaking upward onto `dev`. Only sinks listed in `passUp` cross the boundary.

      ${d.file ./_files/fleet.nix "modules/fleet.nix"}

      ${d.file ./_files/aspects.nix "modules/aspects.nix"}

      Inspect the host NixOS config, embedded user config, and walled standalone home with `nix eval`:

      ${d.sh ''
        nix eval .#nixos
        nix eval .#embeddedHm
        nix eval .#standaloneHm
      ''}

      ${d.output "nix eval .#nixos + .#embeddedHm + .#standaloneHm" res.out}

      With `std.lib.nixos` and `std.lib.homeManager` wired, deploy `dev` via `sudo nixos-rebuild switch --flake .#dev` and the standalone home via `home-manager switch --flake .#vic@dev`.

      Next, see how Yen blends scope arguments with NixOS `pkgs` and `config` in [Args, Partial Modules & Flake Outputs](/behavior/args-and-flake-outputs/).
    '';
  };
}
