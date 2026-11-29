# Start: Simple NixOS + Home Manager intro with two hosts, user pools, and `yen.relations` on `at`.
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
    title = "Your First Fleet";
    section = yen.section.start;
    target = "docs/getting-started.md";
    order = 20;
    badge = "start here";
    summary = "Configure two NixOS hosts and filtered Home Manager user pools using `yen.relations` directly on `at`.";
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
      Start with two hosts (`office` and `qa-box`) and two pools of users: **developers** (`alice`, `bob`) and **designers** (`carol`).
      `office` should include everyone.
      `qa-box` should include **only developers who are testers** (`alice` — skipping `bob`, who is not a tester, and `carol`, who is a designer).

      ## 1. Declare two hosts and user pools

      Put your hosts and users in `modules/hosts.nix`.
      Yen loads every `*.nix` file in `./modules` automatically (skipping `_`-prefixed files).

      ${d.file ./_files/hosts.nix "modules/hosts.nix"}

      ## 2. Filter pools with a Datalog query (`yen.relations`) directly on `at`

      In Yen, `at` accepts Datalog relations directly (`at = yen.relations.devTester;`).
      Here:
      - `devTester` matches any user in `yen.team.dev` with `tester = true` (`alice`).
      - `hostUser` matches everyone on `office`, and only `devTester` on `qa-box`.
      - Each aspect emits both NixOS (`users.users`) and Home Manager (`programs.git`, `programs.neovim`, `programs.zsh`) config in one place.

      ${d.file ./_files/features.nix "modules/features.nix"}

      ## 3. Expose `./modules` from `flake.nix`

      ${d.fileLang "nix" ./_files/_flake.txt "flake.nix"}

      ## 4. Verify and inspect the NixOS and Home Manager output

      Check the fleet and inspect what landed on each host:

      ${d.sh ''
        nix eval .#yen.ok
        nix eval .#nixos
        nix eval .#hm
      ''}

      Notice `office` has `alice`, `bob`, and `carol` with their team tools, while `qa-box` has **only** `alice`:

      ${d.output "nix eval .#nixos + .#hm" res.out}

      To try a ready-to-build NixOS flake right away, initialize the `minimal` template and switch:

      ${d.sh ''
        nix flake init -t github:vic/yen#minimal
        nix eval .#yen.ok
        sudo nixos-rebuild switch --flake .#laptop
      ''}

      Next, see cross-host service inference and whole-fleet rules in [A Real Multi-Host Fleet](/start/one-page-fleet/).
    '';
  };
}
