# Start: Getting started with two hosts, user pools, and semantically separated Datalog access rules.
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
  yen.page.getting-started = {
    title = "Getting Started";
    section = yen.section.start;
    target = "docs/getting-started.md";
    order = 20;
    badge = "start here";
    summary = "Configure two NixOS hosts and filtered Home Manager user pools with clean semantic file separation.";
    checks = {
      eval-ok = res.ok;
      office-has-all-three-users =
        res.out.nixos.office.users.users.alice.isNormalUser
        && res.out.nixos.office.users.users.bob.isNormalUser
        && res.out.nixos.office.users.users.carol.isNormalUser;
      qa-box-has-only-alice =
        res.out.nixos.qa-box.users.users.alice.isNormalUser
        && res.out.nixos.qa-box.users.users.alice.extraGroups == [ "docker" ]
        && !(res.out.nixos.qa-box.users.users ? bob)
        && !(res.out.nixos.qa-box.users.users ? carol)
        && !(res.out.hm.qa-box ? bob)
        && !(res.out.hm.qa-box ? carol);
      pools-received-their-tools =
        res.out.hm.office.alice.programs.neovim.enable
        && res.out.hm.office.alice.programs.zsh.shellAliases.qa == "pytest"
        && res.out.hm.office.bob.programs.neovim.enable
        && !(res.out.hm.office.bob.programs ? zsh)
        && res.out.hm.office.carol.home.packages == [ "inkscape" ];
    };
    body = ''
      Let's build a small two-host configuration (`office` and `qa-box`) with two user pools: **developers** (`alice`, `bob`) and **designers** (`carol`).
      `office` includes everyone; `qa-box` includes **only developers who are testers** (`alice`).

      In Yen, each file owns one clear semantic concern — people, machines, access rules, and tools — and Yen loads every `*.nix` file in `./modules` automatically.

      ## 1. People (`modules/users.nix`)

      Declare your users and checked team pools:

      ${d.file ./_files/users.nix "modules/users.nix"}

      ## 2. Machines (`modules/hosts.nix`)

      Declare the two machines:

      ${d.file ./_files/hosts.nix "modules/hosts.nix"}

      ## 3. Access rules (`modules/access.nix`)

      Keeping Datalog relations in their own file (`access.nix`) keeps policy separate from NixOS options.
      `devTester` finds developers with `tester = true`, and `hostUser` grants access to everyone on `office` and only `devTester` on `qa-box`:

      ${d.file ./_files/access.nix "modules/access.nix"}

      ## 4. NixOS and Home Manager tools (`modules/tools.nix`)

      Now pass `yen.relations.hostUser` and `yen.relations.devTester` directly to `at` inside your NixOS and Home Manager aspects:

      ${d.file ./_files/tools.nix "modules/tools.nix"}

      ## 5. Expose `./modules` from `flake.nix`

      ${d.fileLang "nix" ./_files/_flake.txt "flake.nix"}

      ## 6. Inspect and activate

      Verify the fleet and check what landed on `office` vs `qa-box`:

      ${d.sh ''
        nix eval .#yen.ok
        nix eval .#nixos
        nix eval .#hm
      ''}

      ${d.output "nix eval .#nixos + .#hm" res.out}

      To try this exact multi-file layout ready for `nixos-rebuild`, initialize the `fleet` template (or `minimal` for a single laptop):

      ${d.sh ''
        nix flake init -t github:vic/yen#fleet
        nix eval .#yen.ok
        sudo nixos-rebuild switch --flake .#office
      ''}

      Next, see how services infer placement across machines in [Growing to a Multi-Host Fleet](/start/one-page-fleet/).
    '';
  };
}
