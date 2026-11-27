# Reference & verification page: mechanically evaluates pure templates under `templates/`!
{
  yen,
  yenPkg,
  std,
  rootDir,
  ...
}:
let
  b = builtins;

  noflakeRes = yenPkg.eval {
    args = {
      inherit std;
    };
    modules = rootDir + "/templates/noflake/modules";
  };

  homelabRes = yenPkg.eval {
    args.inputs.yen-std = std;
    modules = rootDir + "/templates/kits-homelab/modules";
  };

  nonNixosRes = yenPkg.eval {
    args.inputs = { };
    modules = rootDir + "/templates/non-nixos/modules";
  };

  multiPlatRes = yenPkg.eval {
    args.inputs.yen-std = std;
    modules = rootDir + "/templates/multi-platform/modules";
  };
in
{
  yen.page.templates = {
    title = "Templates";
    section = yen.section.reference;
    target = "docs/templates.md";
    order = 220;
    summary = "Five ready-to-run starter templates verified continuously by the Yen docs fleet.";
    checks = {
      noflake-ok = noflakeRes.ok && noflakeRes.out.ports.box == [ 22 ];
      homelab-ok =
        homelabRes.ok
        && b.any (p: b.elem "/var/lib/postgresql" (p.directories or [ ])) homelabRes.out.persist.nas;
      non-nixos-ok =
        nonNixosRes.ok
        && nonNixosRes.out.manifests.api.env.STRICT_TLS == "1"
        && !(nonNixosRes.out.manifests.preview.env ? STRICT_TLS);
      multi-platform-ok =
        multiPlatRes.ok
        && b.length multiPlatRes.out.nixosModules.workstation >= 1
        && b.length multiPlatRes.out.darwinModules.book >= 1
        && b.length multiPlatRes.out.homeModules."alice@workstation" >= 1;
    };
    body = ''
      Initialize any template with `nix flake init -t github:vic/yen#<name>`:

      - `minimal` (`default`): minimal NixOS + Home Manager fleet using `yen` and `std`
      - `noflake`: pure-Nix fleet evaluated with `import`, no flakes required
      - `multi-platform`: NixOS + nix-darwin + walled standalone Home Manager via `extends` and `wall = true`
      - `kits-homelab`: multi-host `homelab` + `postgres` kits and Datalog invariants
      - `non-nixos`: pure non-NixOS typed service manifests with production HA invariant
    '';
  };
}
