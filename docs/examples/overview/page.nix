# Start: Overview — a tiny, welcoming first example with four plain ideas.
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
    title = "Overview";
    section = yen.section.start;
    target = "docs/overview.md";
    order = 10;
    summary = "Start with a tiny NixOS and Home Manager example and learn Yen's four building blocks.";
    checks = {
      eval-ok = res.ok;
      laptop-got-docker-and-hostname =
        res.out.nixos.laptop.virtualisation.docker.enable
        && res.out.nixos.laptop.networking.hostName == "laptop";
      alice-got-git-and-alias =
        res.out.hm.laptop.alice.programs.git.enable
        && res.out.hm.laptop.alice.programs.zsh.shellAliases.d == "docker";
      vscode-unfree-bubbled = b.elem "vscode" res.out.unfree.laptop;
    };
    body = ''
      Yen lets you organize NixOS, Home Manager, macOS, and cloud configurations **by feature** while keeping your machine and user inventory as clean typed Nix data.
      You keep writing ordinary NixOS and Home Manager options; Yen handles targeting, composition, and whole-fleet checks in pure Nix with zero external dependencies.

      ## A tiny first example

      First, declare a user and a machine using ${d.std.modules.all}:

      ${d.file ./_files/fleet.nix "modules/hosts.nix"}

      Next, write one small feature that configures Docker on NixOS, sets Alice's `d` alias in Home Manager, and allows `"vscode"` in `unfree` together:

      ${d.file ./_files/features.nix "modules/dev-laptop.nix"}

      Verify the configuration and inspect what Yen produced:

      ${d.sh ''
        nix eval .#yen.ok
        nix eval .#nixos
        nix eval .#hm
      ''}

      ${d.output "nix eval .#nixos + .#hm + .#unfree" res.out}

      With ${d.std.modules.nixos} (or explicit ${d.std.lib.nixos}) wired in your flake, activate your laptop with `sudo nixos-rebuild switch --flake .#laptop`.

      ## Four building blocks

      Start with just these four ideas — everything else in Yen builds cleanly on top of them:

      ${d.table
        [ "Yen concept" "What it is" "Everyday example" ]
        [
          [
            "**Kind & instance**"
            "A typed record for a machine or user (${d.std.modules.nixos} provides `host`, `mac`, `guest`, `user`, `home`)."
            "`yen.host.laptop`, `yen.user.alice`"
          ]
          [
            "**Aspect**"
            "A self-contained feature module that chooses where it applies (`at = ...`)."
            "`yen.aspects.dev-laptop`"
          ]
          [
            "**Sink**"
            "A typed collector (`nixos`, `hm`, `firewall`, `unfree`, or your own shared sink) with an explicit merge rule."
            "`nixos`, `hm`, `unfree`"
          ]
          [
            "**Relations & invariants**"
            "Optional pure-Nix ${d.tupu}-inspired Datalog queries and whole-fleet checks kept in their own semantic files when your fleet grows."
            "`yen.relations.devTester`, `yen.invariants.unique-ip`"
          ]
        ]
      }

      ## Why organize files by semantic meaning

      In Yen, you group files by **what they represent** — `users.nix`, `hosts.nix`, `access.nix`, `dev-tools.nix` — rather than by implementation plumbing.
      Sinks compose cleanly using ${d.cyclejs}-style dataflow so features can emit across OS and user boundaries while staying decoupled from one another.

      Next, start with a working single-file ${d.std.modules.nixos} flake and grow into multi-file user pools in [Getting Started](/start/getting-started/).
    '';
  };
}
