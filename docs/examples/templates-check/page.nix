# Start: Starter templates verified continuously by the Yen docs fleet.
{
  yen,
  yenPkg,
  std,
  rootDir,
  ...
}:
let
  b = builtins;
  d = yen.helpers.docs;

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
    section = yen.section.start;
    target = "docs/templates.md";
    order = 50;
    summary = "Five ready-to-run starter templates checked continuously in CI.";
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
      Initialize any template directly from GitHub:

      ${d.sh "nix flake init -t github:vic/yen#minimal"}

      ${d.table
        [ "Template" "What it shows" ]
        [
          [
            "`minimal` (`default`)"
            "One NixOS host with embedded Home Manager using `yen` and `std`"
          ]
          [
            "`noflake`"
            "Pure-Nix fleet evaluated with `import`, no flakes needed"
          ]
          [
            "`multi-platform`"
            "NixOS, nix-darwin, and walled standalone Home Manager via `extends` and `wall = true`"
          ]
          [
            "`kits-homelab`"
            "Multi-host `homelab` and `postgres` kits with a Datalog invariant"
          ]
          [
            "`non-nixos`"
            "Non-NixOS typed service manifests with a production replica invariant"
          ]
        ]
      }

      Here is the complete `minimal` flake so you can see how small the entrypoint stays:

      ${d.file (rootDir + "/templates/minimal/flake.nix") "templates/minimal/flake.nix"}

      And here is the live evaluated manifest produced by the `non-nixos` template:

      ${d.value nonNixosRes.out.manifests}
    '';
  };
}
