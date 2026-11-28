# Behavior: Auto-filled args, partial `__functionArgs` for NixOS/HM modules, `yen.flake`, and `result.targets`.
{
  yen,
  yenPkg,
  ...
}:
let
  b = builtins;
  d = yen.helpers.docs;
  res = yenPkg.eval ./_files;
  wrappedMod = b.head (b.head res.out.modules.web).imports;
  evaluatedMod = wrappedMod { pkgs.curl = true; };
in
{
  yen.page.args-and-flake-outputs = {
    title = "Args, Partial Modules & Flake Outputs";
    section = yen.section.behavior;
    target = "docs/args-and-flake-outputs.md";
    order = 50;
    summary = "Mix Yen scope args and NixOS `pkgs`/`config` in one function, shape `yen.flake`, and expose `.#yen.targets`.";
    checks = {
      eval-ok = res.ok;
      open-pkgs-arg = b.attrNames wrappedMod.__functionArgs == [ "pkgs" ];
      partial-module-runs =
        evaluatedMod.hostName == "web" && evaluatedMod.addr == "192.0.2.10" && evaluatedMod.hasCurl;
      flake-shaped = res.flake.hostNames == [ "web" ];
      target-module-ready = b.length res.targets.host.web.module.imports == 1;
    };
    body = ''
      When an aspect value is a function, Yen inspects its named arguments and fills every Yen argument automatically:

      - **Scope & ancestors:** `scope`, `self`, and any ancestor kind name (such as `host`, `machine`, `place`, `user`).
      - **Sinks & settings:** any sink name in scope (or `sinks.<name>`) and aspect `settings`.
      - **Open platform args:** any unknown argument (such as `pkgs`, `config`, or `lib`) stays open in `__functionArgs`. NixOS and Home Manager fill those arguments later.

      ${d.file ./_files/fleet.nix "modules/fleet.nix"}

      ${d.file ./_files/aspects.nix "modules/aspects.nix"}

      Inspect the custom flake output directly with `nix eval .#hostNames`, while NixOS fills `pkgs` when building `nixosConfigurations.web`:

      ${d.output "nix eval .#hostNames + evaluated partial module" {
        openArgs = b.attrNames wrappedMod.__functionArgs;
        evaluated = evaluatedMod;
        flakeHostNames = res.flake.hostNames;
      }}

      ## Incremental adoption via `.#yen.targets`

      Even without custom `out` wiring, every flake exposes `.#yen.targets.<kind>.<name>.module` combining its `nixos`, `darwin`, and `home` sinks.
      You can pass `inputs.fleet.yen.targets.host.web.module` straight into an existing `nixpkgs.lib.nixosSystem` call while migrating step by step.

      Next, explore pure-Nix Datalog in [Pure-Nix Datalog & Relations](/datalog/relations-and-rules/).
    '';
  };
}
