# Start: Five verified starter templates including the full minimal flake and fleet module.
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
    title = "Starter Templates";
    section = yen.section.start;
    target = "docs/templates.md";
    order = 50;
    summary = "Five ready-to-run starter templates tested continuously in CI.";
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
      Initialize any template directly from GitHub, check it, and switch or inspect its outputs:

      ${d.sh ''
        nix flake init -t github:vic/yen#minimal
        nix eval .#yen.ok
        sudo nixos-rebuild switch --flake .#laptop
      ''}

      ${d.table
        [ "Template" "Best starting point for" "First command" ]
        [
          [
            "`minimal` (`default`)"
            "A NixOS machine with embedded Home Manager using `yen` and `std`"
            "`sudo nixos-rebuild switch --flake .#laptop`"
          ]
          [
            "`noflake`"
            "Plain Nix (`import` / `default.nix`) without flakes"
            "`nix eval --json -f default.nix ok`"
          ]
          [
            "`multi-platform`"
            "NixOS, macOS (`nix-darwin`), and walled standalone Home Manager together"
            "`nix eval .#yen.ok`"
          ]
          [
            "`kits-homelab`"
            "Multi-host `homelab` and `postgres` kits with a fleet rule"
            "`nix eval --json .#firewall`"
          ]
          [
            "`non-nixos`"
            "Kubernetes/service manifests with a production replica rule"
            "`nix eval --json .#manifests`"
          ]
        ]
      }

      ## Inside the `minimal` template

      Here is the complete `minimal` starter so you can see how little wiring a real NixOS + Home Manager flake needs.

      ${d.file (rootDir + "/templates/minimal/flake.nix") "flake.nix"}

      ${d.file (rootDir + "/templates/minimal/modules/fleet.nix") "modules/fleet.nix"}

      And if you are generating non-NixOS manifests with the `non-nixos` template, `nix eval --json .#manifests` outputs:

      ${d.output "nix eval .#manifests" nonNixosRes.out.manifests}

      Next, learn how to replace fragile string tags with checked references in [Typed Inventory & Ref Enums](/model/kinds-and-extends/).
    '';
  };
}
