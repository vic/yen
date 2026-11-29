# Start: Why Yen? — plain-English overview grounded in NixOS and Home Manager.
{
  yen,
  yenPkg,
  std,
  ...
}:
let
  b = builtins;
  d = yen.helpers.docs;
  res = yenPkg.eval {
    args = {
      inherit std;
    };
    modules = [
      ./_files
      d.stdOut
      (
        { yen, ... }:
        {
          yen.kinds.host.sinks.unfree.into.out =
            { host, unfree, ... }:
            if unfree == [ ] then { } else { unfree.${host.name} = unfree; };
        }
      )
    ];
  };
in
{
  yen.page.overview = {
    title = "Why Yen?";
    section = yen.section.start;
    target = "docs/overview.md";
    order = 10;
    summary = "What Yen solves over a custom NixOS and Home Manager repo, explained in four plain ideas.";
    checks = {
      eval-ok = res.ok;
      laptop-got-docker-and-bluetooth =
        res.out.nixos.laptop.virtualisation.docker.enable
        && res.out.nixos.laptop.hardware.bluetooth.enable
        && res.out.nixos.laptop.services.openssh.enable;
      server-got-ssh-only =
        res.out.nixos.server.services.openssh.enable && !(res.out.nixos.server ? virtualisation);
      alice-got-git-and-alias =
        res.out.hm.laptop.alice.programs.git.enable
        && res.out.hm.laptop.alice.programs.zsh.shellAliases.d == "docker";
      vscode-unfree-bubbled = b.elem "vscode" res.out.unfree.laptop;
    };
    body = ''
      If you have maintained a NixOS and Home Manager repo for a few years, four frustrations probably sound familiar.

      1. **One feature lives in four files.** Enabling Docker or VS Code means editing a NixOS host file, a Home Manager profile, `allowUnfreePredicate`, and firewall rules separately.
      2. **Glue code takes over.** You write `mkHost` helpers, pass `specialArgs` down three layers, and guard modules with fragile `lib.mkIf` checks on string tags.
      3. **Priority fights hide bugs.** Two modules touch the same option, and someone slaps `lib.mkForce` on top until the next refactor breaks it.
      4. **NixOS checks one host at a time.** Duplicate LAN IPs, broken cross-host links, or missing backups slip straight into `nixos-rebuild`.

      Yen fixes all four in pure Nix with zero external dependencies.
      You keep standard NixOS and Home Manager modules, and Yen handles how they target machines, combine, and verify as one fleet.

      ## Four ideas, mapped to Nix

      ${d.table
        [ "Yen word" "Plain-English meaning" "What it replaces in Nix" ]
        [
          [
            "**Kind & instance**"
            "A typed record for a machine, user, or service (`std.modules.all` already defines `host`, `mac`, `guest`, `user`, `home`)."
            "Untyped `hosts.nix` attrsets and `specialArgs`."
          ]
          [
            "**Aspect**"
            "A self-contained feature module that declares where it applies (`at = ...`)."
            "Manual `imports = [ ... ]` lists and scattered `lib.mkIf` blocks."
          ]
          [
            "**Sink**"
            "A typed bucket where features drop config (`nixos`, `hm`, `firewall`, `unfree`, or your own shared bucket) with an explicit combine rule."
            "Ad-hoc module merging, `mkForce` battles, and duplicated lists."
          ]
          [
            "**Invariant**"
            "A pure-Nix rule checked across every host and user together before anything builds."
            "Per-host `assertions` that cannot see other machines."
          ]
        ]
      }

      ## One feature across NixOS, Home Manager, and unfree

      First, declare your machines and users using `std.modules.all`.
      You do not have to write schema boilerplate to start.

      ${d.file ./_files/fleet.nix "modules/fleet.nix"}

      Next, write two small features.
      Notice `workstation-dev` enables Bluetooth and Docker on NixOS, sets Alice's `d` alias in Home Manager, and allows `"vscode"` in `unfree` all in one place.
      `server` never receives workstation settings.

      ${d.file ./_files/features.nix "modules/features.nix"}

      Verify the whole fleet and inspect the evaluated config from your shell:

      ${d.sh ''
        nix eval .#yen.ok
        nix eval .#nixos
        nix eval .#hm
      ''}

      ${d.output "nix eval .#nixos + .#hm + .#unfree" res.out}

      With `std.lib.nixos` wired in `flake.nix`, activate your laptop with `sudo nixos-rebuild switch --flake .#laptop`.

      ## What this unlocks as your repo grows

      - **Checked references instead of string tags.** Mistyping `yen.host.lpatop` fails immediately with a suggestion instead of silently disabling a feature.
      - **Whole-fleet verification.** Every `at` selector and `yen.invariants` rule runs in one ${d.tupu}-inspired Datalog solver, catching cross-host mistakes before deployment.
      - **Two-way composition.** Sinks follow ${d.cyclejs} dataflow so users can request host services upward, read host state downward, and stay walled off in standalone Home Manager.
      - **Beyond NixOS.** The exact same fleet can emit nix-darwin, Kubernetes manifests, Terraform JSON, AI tool configs, and CI workflows.

      Next, build your first working NixOS and Home Manager flake in [Your First Fleet](/start/getting-started/).
    '';
  };
}
