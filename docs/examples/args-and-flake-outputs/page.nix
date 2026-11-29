# Behavior: Mixing Yen fleet data (`host`, `user`, `settings`) with NixOS `pkgs`/`config`/`lib` without `specialArgs`.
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
  yen.page.args-and-flake-outputs = {
    title = "Mixing Fleet Data with `pkgs` and `config`";
    section = yen.section.behavior;
    target = "docs/args-and-flake-outputs.md";
    order = 40;
    summary = "Read `host`, `user`, `pkgs`, `lib`, and `config` in the same NixOS or Home Manager module without `specialArgs`.";
    checks = {
      eval-ok = res.ok;
      resolved-both-host-and-pkgs =
        res.out.nixos.web.networking.hostName == "web"
        && res.out.nixos.web.environment.variables.HOST_ADDR == "198.51.100.20"
        && res.out.nixos.web.environment.systemPackages == [ "pkgs.curl" ];
      targets-handle-exists = res.targets.host.web ? module;
    };
    body = ''
      In a custom NixOS flake, reading your own host metadata inside a NixOS module means threading `specialArgs` through every `nixosSystem` call and `extraSpecialArgs` through Home Manager.

      In Yen, you simply write `{ host, pkgs, lib, config, ... }:` directly in your aspect.
      Yen fills in the arguments it owns (`host`, `user`, `settings`, `sinks`, `peers`) and leaves `pkgs`, `lib`, and `config` open for `nixpkgs.lib.nixosSystem` or `home-manager` to supply later.

      ${d.file ./_files/fleet.nix "modules/fleet.nix"}

      ${d.file ./_files/aspects.nix "modules/aspects.nix"}

      When `nixosSystem` evaluates the module, both Yen's fleet fields and NixOS's `pkgs`/`lib`/`config` resolve seamlessly:

      ${d.output "nix eval .#nixos.web" res.out.nixos.web}

      ## Arguments Yen can fill automatically

      - **Any enclosing kind name**: `host`, `mac`, `user`, `home`, `machine`, `disk`, etc.
      - **Current context**: `scope`, `settings`, `peers` (inside kits), `sinks` (and any individual sink name like `osConfig` or `aiMcp`).
      - **Custom flake args**: anything passed via `yen.mkFlake { inherit inputs myLib; } ./modules`.
      - **Untouched NixOS/HM args**: `pkgs`, `lib`, `config`, `options`, `modulesPath` are passed straight through to `evalModules`.

      ## Plugging one host into an existing `flake.nix`

      You do not have to move `nixosConfigurations` into Yen right away.
      Every evaluated fleet automatically exposes a ready-to-import NixOS/HM module per target at `.#yen.targets.<kind>.<name>.module`:

      ${d.nix ''
        nixosConfigurations.web = nixpkgs.lib.nixosSystem {
          system = "x86_64-linux";
          modules = [
            ./hardware-configuration.nix
            self.yen.targets.host.web.module
          ];
        };
      ''}

      Next, see how reactive `cycle` components inspect the whole fleet and wrap upstream modules in [Reactive Fleet Patterns & Middleware (`cycle`)](/behavior/cycle-reactivity/).
    '';
  };
}
