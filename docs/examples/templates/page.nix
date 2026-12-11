# Start: Seven verified starter templates including `minimal`, `fleet`, and `deploy-fleet`.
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
  # a template name links to its directory on GitHub; Run opens it in the "Try it" drawer
  tplLink = name: "[`${name}`](${d.src "templates/${name}/"})";
  runButton =
    name:
    ''<button type="button" class="yen-action yen-ghost" data-try="template=${name}">Run</button>'';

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

  deployFleetRes = yenPkg.eval {
    args = {
      inherit std;
      inputs.yen-std = std;
    };
    modules = rootDir + "/templates/deploy-fleet/modules";
  };

  nonNixosRes = yenPkg.eval {
    args.inputs = { };
    modules = rootDir + "/templates/non-nixos/modules";
  };

  multiPlatRes = yenPkg.eval {
    args.inputs = {
      yen-std = std;
      nixpkgs = {
        lib.nixosSystem = args: { nixosSystem = args; };
        legacyPackages.x86_64-linux = {
          system = "x86_64-linux";
        };
      };
      home-manager.lib.homeManagerConfiguration = args: { homeManager = args; };
    };
    modules = rootDir + "/templates/multi-platform/modules";
  };
in
{
  yen.page.templates = {
    title = "Starter Templates";
    section = yen.section.start;
    target = "docs/templates.md";
    order = 50;
    summary = "Seven ready-to-run starter templates tested continuously in CI.";
    checks = {
      noflake-ok = noflakeRes.ok && noflakeRes.out.ports.box == [ 22 ];
      homelab-ok =
        homelabRes.ok
        && b.any (p: b.elem "/var/lib/postgresql" (p.directories or [ ])) homelabRes.out.persist.nas;
      deploy-fleet-ok =
        deployFleetRes.ok
        && deployFleetRes.out.agenixPendingHosts == [ "edge" ]
        && deployFleetRes.out.agenixRecipients ? "postgres-creds.age";
      non-nixos-ok =
        nonNixosRes.ok
        && nonNixosRes.out.manifests.api.env.STRICT_TLS == "1"
        && !(nonNixosRes.out.manifests.preview.env ? STRICT_TLS);
      multi-platform-ok =
        multiPlatRes.ok
        && multiPlatRes.out.nixosConfigurations.workstation.nixosSystem.system == "x86_64-linux"
        && b.length multiPlatRes.out.homeConfigurations."alice@workstation".homeManager.modules >= 1
        && b.length multiPlatRes.out.darwinModules.book >= 1;
    };
    body = ''
      Initialize any template directly from GitHub, check it, and switch or inspect its outputs:

      ${d.sh ''
        nix flake init -t github:vic/yen#minimal
        nix eval .#yen.ok
        sudo nixos-rebuild switch --flake .#laptop
      ''}

      ${d.table
        [ "Template" "Best starting point for" "First command" "" ]
        [
          [
            "${tplLink "minimal"} (`default`)"
            "Smallest single-host NixOS and embedded Home Manager flake"
            "`sudo nixos-rebuild switch --flake .#laptop`"
            (runButton "minimal")
          ]
          [
            (tplLink "fleet")
            "Semantic multi-file NixOS and Home Manager fleet with user pools and separated `access.nix` Datalog rules"
            "`sudo nixos-rebuild switch --flake .#office`"
            (runButton "fleet")
          ]
          [
            (tplLink "noflake")
            "Plain Nix (`default.nix`) without flakes"
            "`nix eval --json -f default.nix ok`"
            (runButton "noflake")
          ]
          [
            (tplLink "multi-platform")
            "NixOS, macOS (`nix-darwin`), and walled standalone Home Manager together"
            "`nix eval .#yen.ok`"
            (runButton "multi-platform")
          ]
          [
            (tplLink "kits-homelab")
            "Multi-host ${d.std.kits.homelab} and ${d.std.kits.postgres} kits with separated `rules.nix` invariant"
            "`nix eval --json .#firewall`"
            (runButton "kits-homelab")
          ]
          [
            (tplLink "deploy-fleet")
            "Multi-host deployment fleet with ${d.std.kits.tailscale}, ${d.std.kits.caddy}, ${d.std.kits.replicated}, ${d.std.kits.agenix}, ${d.std.kits.disko}, and ${d.std.lib.deployRs}"
            "`nix eval --json .#agenixRecipients`"
            (runButton "deploy-fleet")
          ]
          [
            (tplLink "non-nixos")
            "Kubernetes/service manifests with a production replica invariant"
            "`nix eval --json .#manifests`"
            (runButton "non-nixos")
          ]
        ]
      }

      ## Inside the `minimal` template

      Here is the complete `minimal` starter powered by ${d.std.modules.nixos} — notice `flake.nix` is a single `yen.mkFlake` line and `modules/fleet.nix` handles NixOS and embedded Home Manager together:

      ${d.file (rootDir + "/templates/minimal/flake.nix") "flake.nix"}

      ${d.file (rootDir + "/templates/minimal/modules/fleet.nix") "modules/fleet.nix"}

      For a multi-file layout organized by semantic concern (`users.nix`, `hosts.nix`, `access.nix`, `tools.nix`, `outputs.nix`), run `nix flake init -t github:vic/yen#fleet`.

      And if you are generating non-NixOS manifests with the `non-nixos` template, `nix eval --json .#manifests` outputs:

      ${d.output "nix eval .#manifests" nonNixosRes.out.manifests}

      Next, see how checked references model hardware and machines in [Typed Inventory & Ref Enums](/model/kinds-and-extends/).
    '';
  };
}
