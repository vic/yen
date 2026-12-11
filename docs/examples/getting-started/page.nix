# Start: Progressive onboarding — start with single-file `std.modules.nixos` (`minimal`), then grow into multi-file user pools (`fleet`).
{
  yen,
  yenPkg,
  std,
  rootDir,
  ...
}:
let
  d = yen.helpers.docs;
  minimalRes = yenPkg.eval {
    args = {
      inputs = {
        yen-std = std;
        nixpkgs = {
          lib.nixosSystem = args: { nixosSystem = args; };
          legacyPackages.x86_64-linux = {
            system = "x86_64-linux";
          };
        };
      };
    };
    modules = [
      (rootDir + "/templates/minimal/modules")
      d.stdOut
    ];
  };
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
    summary = "Start with one concise `std.modules.nixos` file (`minimal`), then split into clean multi-file hosts, user pools, and access rules (`fleet`).";
    checks = {
      minimal-eval-ok =
        minimalRes.ok
        && minimalRes.out.nixosConfigurations.laptop.nixosSystem.system == "x86_64-linux"
        && minimalRes.out.nixos.laptop.networking.hostName == "laptop"
        && minimalRes.out.hm.laptop.alice.home.username == "alice";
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
      ## Part 1: Your first NixOS + Home Manager flake (`minimal`)

      If you only want a single laptop or server first, you only need **four ideas**:
      1. **Kinds**: typed schemas (`host`, `user`) already defined by ${d.std.modules.nixos}.
      2. **Instances**: your machines and people (`yen.host.laptop`, `yen.user.alice`).
      3. **Aspects**: feature modules (`yen.aspects.base-os`) targeting `at = yen.kinds.host` or `yen.kinds.user`.
      4. **Sinks**: output buckets (`nixos`, `hm`) that ${d.std.modules.nixos} wires straight into `nixosConfigurations` and embedded `home-manager.users` with zero boilerplate.

      Initialize the `minimal` template to get these two files:

      ${d.sh ''
        nix flake init -t github:vic/yen#minimal
        nix eval .#yen.ok
        sudo nixos-rebuild switch --flake .#laptop
      ''}

      ${d.file (rootDir + "/templates/minimal/flake.nix") "flake.nix"}

      ${d.file (rootDir + "/templates/minimal/modules/fleet.nix") "modules/fleet.nix"}

      Notice you do **not** need to configure Datalog rules or `cycle` middleware yet — plain `at`, `nixos`, and `hm` take you all the way to a working system.

      ---

      ## Part 2: Growing into multiple files (`fleet`)

      When you add more machines and users, split `./modules` by semantic concern — Yen loads every `*.nix` file in `./modules` automatically (ignoring files starting with `_`).

      Let's look at a two-host setup (`office` and `qa-box`) with two user pools: **developers** (`alice`, `bob`) and **designers** (`carol`), where `office` includes everyone and `qa-box` includes only `devTester` (`alice`).

      ### 1. People (`modules/users.nix`)

      ${d.file ./_files/users.nix "modules/users.nix"}

      ### 2. Machines (`modules/hosts.nix`)

      ${d.file ./_files/hosts.nix "modules/hosts.nix"}

      ### 3. Access rules (`modules/access.nix`)

      Putting access rules in their own file (`access.nix`) keeps policy separate from NixOS options.
      (We will cover the Datalog rule syntax in detail later in [Derived Topology & Multi-Hop Rules](/datalog/relations-and-rules/).)

      ${d.file ./_files/access.nix "modules/access.nix"}

      ### 4. NixOS and Home Manager tools (`modules/tools.nix`)

      Pass `yen.relations.hostUser` and `yen.relations.devTester` directly to `at` inside your NixOS and Home Manager aspects:

      ${d.file ./_files/tools.nix "modules/tools.nix"}

      ### 5. Inspect and activate

      ${d.sh ''
        nix flake init -t github:vic/yen#fleet
        nix eval .#yen.ok
        nix eval .#nixos
        nix eval .#hm
        sudo nixos-rebuild switch --flake .#office
      ''}

      ${d.output "nix eval .#nixos + .#hm" res.out}

      Next, see how services infer placement across machines in [Growing to a Multi-Host Fleet](/start/one-page-fleet/).
    '';
  };
}
