# Std: Multi-platform `std.modules.machines` + `std.modules.targets` and non-NixOS targets.
{
  yen,
  yenPkg,
  std,
  ...
}:
let
  d = yen.helpers.docs;
  platRes = yenPkg.eval [
    std.modules.machines
    ./_files/machines.nix
  ];
  nonNixosRes = yenPkg.eval ./_files/_non-nixos.nix;
in
{
  yen.page.machines-and-targets = {
    title = "Multi-Platform Machines & Targets";
    section = yen.section.std;
    target = "docs/machines-and-targets.md";
    order = 20;
    summary = "Model NixOS, nix-darwin, Home Manager, guests, and non-NixOS targets cleanly in one fleet.";
    checks = {
      plat-ok = platRes.ok;
      workstation-got-os-only = platRes.out.nixosCount.workstation == 1;
      mac-got-os = platRes.out.darwinCount.book == 1;
      home-got-hm = platRes.out.homeCount."alice@workstation" == 1;
      non-nixos-ok =
        nonNixosRes.ok
        && nonNixosRes.out.manifests.api.replicas == 3
        && nonNixosRes.out.manifests.api.env.STRICT_TLS == "1";
    };
    body = ''
      The zero-dependency `std/` sub-flake (`github:vic/yen?dir=std`) ships a shared topology in `std.modules.machines`:

      - `place` is the base kind for anything that holds packages, unfree names, and `osConfig`.
      - `machine` extends `place` (`host`, `mac`, and `guest` extend `machine`, inheriting `os` forwarding automatically).
      - `home` extends `place` with `wall = true` and `passUp = [ yen.kinds.root.sinks.out ]` so standalone Home Manager configs never leak OS settings upward.
      - `yen.system.{x86_64-linux,aarch64-linux,aarch64-darwin,x86_64-darwin}` are typed refs, never strings.

      ${d.file ./_files/machines.nix "modules/machines.nix"}

      With `std.lib.{nixos,darwin,homeManager,hmIntoHost,microvmGuest,mkSystem}`, those `nixos`, `darwin`, and `hm` sinks turn into real `nixosConfigurations`, `darwinConfigurations`, and `homeConfigurations`.
      For this pure check, `workstation` receives only its 1 shared `os` module because `home.wall` blocked `alice-hm`'s `nixos` emission:

      ${d.value platRes.out}

      ## Non-NixOS targets

      Because Yen has zero NixOS dependencies, the exact same engine models Kubernetes manifests, OCI specs, Terraform JSON, or static configs with full Datalog invariants:

      ${d.file ./_files/_non-nixos.nix "modules/services.nix"}

      Evaluating `services.nix` yields:

      ${d.value nonNixosRes.out.manifests}

      Next, see how cross-cutting resources collect across hosts and users in [Shared Resources Protocol](/std/resources-protocol/).
    '';
  };
}
