# Std: Splitting a reusable Yen module library from a personal fleet with zero forks.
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
      ./_files/library.nix
      ./_files/consumer.nix
      d.stdOut
    ];
  };
in
{
  yen.page.reusable-libraries = {
    title = "Reusable Libraries vs Personal Fleets";
    section = yen.section.std;
    target = "docs/reusable-libraries.md";
    order = 10;
    summary = "Share generic NixOS and Home Manager features as a reusable Yen library while keeping personal hosts, users, and overrides cleanly separated.";
    checks = {
      eval-ok = res.ok;
      ssh-port-customized = res.out.nixos.workstation.services.openssh.ports == [ 2222 ];
      alice-opted-into-rust =
        res.out.hm.workstation.alice.programs.cargo.enable
        && res.out.hm.workstation.alice.programs.zsh.enable
        && res.out.nixos.workstation.environment.variables.CARGO_INCREMENTAL == "1";
      bob-dropped-default-shell = !(res.out.hm.workstation ? bob);
    };
    body = ''
      Most people want to share their best NixOS and Home Manager modules across work, personal machines, and teammates — without leaking their usernames, hostnames, or SSH keys, and without forcing everyone to fork the repo.

      In Yen, splitting a **reusable library** (`./yen-modules`) from a **personal fleet** (`./modules`) takes zero custom option boilerplate:
      - Library files declare **default** aspects (with `at`), **opt-in capabilities** (without `at`), typed `settings`, and reusable `kits`.
      - Any downstream flake imports `[ inputs.my-lib.yenModules ./modules ]`, declares its own hosts and users, opts in with `use`, tunes parameters via `settings`, and opts out of defaults with `drop` or `drop.subtree`.

      ## 1. The reusable library (zero personal data)

      ${d.file ./_files/library.nix "yen-modules/defaults.nix"}

      Export that folder directly from your library's `flake.nix`:

      ${d.nix ''
        outputs = { ... }: {
          yenModules = ./yen-modules;
        };
      ''}

      ## 2. A downstream fleet consuming it with zero forks

      Here a consumer brings their own users (`alice` and `bob`) and host (`workstation`).
      Alice opts into `lib-dev-rust`, Bob drops `lib-shell-defaults`, and `workstation` tunes `lib-ssh` to port `2222`:

      ${d.file ./_files/consumer.nix "modules/fleet.nix"}

      Inspect the evaluated NixOS and Home Manager outputs:

      ${d.output "nix eval .#nixos + .#hm" res.out}

      ## Why this scales cleanly

      - **No `mkEnableOption` boilerplate**: an aspect without `at` is automatically opt-in via `use = [ yen.aspects.<name> ]`.
      - **Clean opt-out**: `drop = [ yen.aspects.<name> ]` disables a default on one host or user, while `drop.subtree = [ ... ]` disables it across a host and all its users.
      - **Zero leaks**: test your library standalone in CI with a synthetic test user to guarantee no personal hostnames or secrets ever creep into `./yen-modules`.

      Next, drive Linux, macOS, Kubernetes, and Terraform from one inventory in [NixOS, macOS, Kubernetes & Terraform](/std/machines-and-targets/).
    '';
  };
}
