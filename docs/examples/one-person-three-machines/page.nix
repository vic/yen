# Recipe: one person's NixOS laptop, Mac, cloud shell home, and Neovim package from one set of aspects.
{
  yen,
  yenPkg,
  std,
  ...
}:
let
  b = builtins;
  d = yen.helpers.docs;
  # Stand-ins for flake inputs. Each builder returns the arguments Yen gave it, so the checks read them.
  inputs = {
    nixpkgs.lib.nixosSystem = args: { nixosSystem = args; };
    nixpkgs.legacyPackages = b.listToAttrs (
      map
        (s: {
          name = s;
          value.system = s;
        })
        [
          "x86_64-linux"
          "aarch64-darwin"
        ]
    );
    nix-darwin.lib.darwinSystem = args: { darwinSystem = args; };
    home-manager.lib.homeManagerConfiguration = args: { homeManagerConfiguration = args; };
    nvf.lib.neovimConfiguration = args: { neovim = args; };
  };
  res = yenPkg.eval {
    args = {
      inherit std inputs;
    };
    modules = [ ./_files/workstations.nix ];
  };
  # Each module wraps one emitted value; apply it to stub module arguments to read it.
  unwrap = m: (x: if b.isFunction x then x { config = { }; } else x) (b.head (m.imports or [ m ]));
  laptopMods = map unwrap res.out.nixosConfigurations.laptop.nixosSystem.modules;
  laptopWith = key: b.head (b.filter (m: m ? ${key}) laptopMods);
  laptop = {
    homeManager = map unwrap (laptopWith "home-manager").home-manager.users.ana.imports;
    persistence = (laptopWith "environment").environment.persistence;
    vscodeAllowed = (laptopWith "nixpkgs").nixpkgs.config.allowUnfreePredicate { pname = "vscode"; };
    overlays = b.length (laptopWith "nixpkgs").nixpkgs.overlays;
  };
  studio = res.out.darwinConfigurations.studio.darwinSystem;
  shell = res.out.homeConfigurations."ana@cloud-shell".homeManagerConfiguration;
  neovim = b.mapAttrs (_: p: {
    system = p.neovim.pkgs.system;
    modules = map unwrap p.neovim.modules;
  }) res.out.packages;
in
{
  yen.page.one-person-three-machines = {
    title = "One Person, Three Machines";
    section = yen.section.recipes;
    target = "docs/one-person-three-machines.md";
    order = 25;
    summary = "Build a NixOS laptop with impermanence, a Mac, a standalone cloud shell home, and a Neovim package from one set of aspects.";
    checks = {
      eval-ok = res.ok;
      laptop-embeds-anas-home = laptop.homeManager == [ { programs.git.enable = true; } ];
      laptop-persists-docker-and-allows-vscode =
        laptop.persistence == {
          "/persist" = {
            directories = [ "/var/lib/docker" ];
            files = [ ];
          };
        }
        && laptop.vscodeAllowed
        && laptop.overlays == 1;
      mac-builds-for-aarch64-darwin =
        studio.system == "aarch64-darwin"
        && map unwrap studio.modules == [ { system.defaults.dock.autohide = true; } ];
      cloud-shell-is-a-standalone-home =
        shell.pkgs.system == "x86_64-linux"
        && map unwrap shell.modules == [ { programs.git.enable = true; } ];
      neovim-built-per-system =
        neovim == {
          x86_64-linux = {
            system = "x86_64-linux";
            modules = [ { vim.lsp.enable = true; } ];
          };
          aarch64-darwin = {
            system = "aarch64-darwin";
            modules = [ { vim.lsp.enable = true; } ];
          };
        };
    };
    body = ''
      Ana has a NixOS laptop, a Mac, and a cloud shell where only Home Manager runs.
      Each machine is one instance, each wish is one aspect, and six `std.lib` helpers turn sinks into what the tools expect.

      ${d.file ./_files/workstations.nix "modules/workstations.nix"}

      ## The NixOS laptop

      ${d.std.lib.nixos} builds `nixosConfigurations.laptop` from four modules.
      ${d.std.lib.hmIntoHost} puts Ana's `hm` modules under `home-manager.users.ana`.
      ${d.std.lib.persistModule} turns `persist` requests into `environment.persistence."/persist"` for impermanence.
      ${d.std.lib.nixpkgsModule} allows the unfree packages that any aspect on the laptop or its users asked for, and adds their overlays:

      ${d.output "the laptop's modules, read back" laptop}

      ## The Mac and the cloud shell

      ${d.std.lib.darwin} takes the same arguments as ${d.std.lib.nixos} and writes `darwinConfigurations`; `studio` builds for `aarch64-darwin`, the `mac` default.
      ${d.std.lib.homeManager} builds `homeConfigurations."ana@cloud-shell"` with the packages of the home's system:

      ${d.output "darwinConfigurations.studio + homeConfigurations.\"ana@cloud-shell\"" {
        studio = {
          inherit (studio) system;
          modules = map unwrap studio.modules;
        };
        cloudShell = {
          system = shell.pkgs.system;
          modules = map unwrap shell.modules;
        };
      }}

      ## Neovim as a package

      ${d.std.lib.nvf} builds `packages.<system>.neovim` with NVF (or Nixvim) from the modules of a sink.
      One `editor` instance per system gives Ana the same editor on Linux and macOS:

      ${d.output "nix eval .#packages --apply builtins.attrNames" neovim}

      Next, ship these machines in [Deploy & Cloud Outputs](/std/deploy-and-cloud/).
    '';
  };
}
