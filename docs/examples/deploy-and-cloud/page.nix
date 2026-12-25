# Std: deploy outputs (colmena, deploy-rs), Kubernetes and Terraform from sinks, and aspect-declared flake inputs.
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
    nixpkgs = {
      lib.nixosSystem = args: { nixosSystem = args; };
      legacyPackages.x86_64-linux.system = "x86_64-linux";
    };
    nixidy.lib.mkEnv = args: { nixidy = args; };
    terranix.lib.terranixConfiguration = args: { terranix = args; };
  };
  res = yenPkg.eval {
    args = {
      inherit std inputs;
    };
    modules = [ ./_files/deploy.nix ];
  };
  # deploy-rs runs on built configurations, so it is called in `flake.nix`, after `yen.mkFlake`.
  deployRs = std.lib.deployRs {
    configurations = res.out.nixosConfigurations;
    activate = cfg: "activate ${b.toString (b.length cfg.nixosSystem.modules)} modules";
    hostname = name: _: "${name}.example.com";
  };
  unwrap = m: b.head m.imports;
  hive = b.mapAttrs (
    n: v:
    if n == "meta" then
      b.attrNames v
    else
      {
        deployment = v.deployment;
        modules = map unwrap v.imports;
      }
  ) res.out.colmena;
  shop = {
    k8s = map unwrap res.out.k8sConfigurations.shop.nixidy.modules;
    terraform = map unwrap res.out.terraformConfigurations.shop.terranix.modules;
  };
in
{
  yen.page.deploy-and-cloud = {
    title = "Deploy & Cloud Outputs";
    section = yen.section.std;
    target = "docs/deploy-and-cloud.md";
    order = 27;
    summary = "Ship hosts with colmena or deploy-rs, render a Kubernetes app and its cloud DNS from sinks, and let aspects declare the flake inputs they need.";
    checks = {
      eval-ok = res.ok;
      colmena-one-node-per-host-and-one-meta =
        hive == {
          meta = [ "nixpkgs" ];
          web1 = {
            deployment.targetHost = "203.0.113.11";
            modules = [ { services.nginx.enable = true; } ];
          };
          web2 = {
            deployment.targetHost = "203.0.113.12";
            modules = [ { services.nginx.enable = true; } ];
          };
        };
      deploy-rs-node-per-configuration =
        deployRs.deploy.nodes == {
          web1 = {
            hostname = "web1.example.com";
            profiles.system = {
              user = "root";
              sshUser = "root";
              path = "activate 1 modules";
            };
          };
          web2 = {
            hostname = "web2.example.com";
            profiles.system = {
              user = "root";
              sshUser = "root";
              path = "activate 1 modules";
            };
          };
        };
      shop-gets-deployment-and-dns =
        shop == {
          k8s = [
            {
              applications.shop.resources.deployments.shop.spec.template.spec.containers = [
                {
                  name = "shop";
                  image = "ghcr.io/example/shop:3.1";
                }
              ];
            }
          ];
          terraform = [
            {
              resource.cloudflare_record.shop = {
                name = "shop.example.com";
                type = "CNAME";
                content = "lb.example.com";
              };
            }
          ];
        };
      flake-inputs-collected =
        res.out.flakeInputs == {
          colmena.url = "github:zhaofengli/colmena";
          nixidy.url = "github:arnarg/nixidy";
          terranix.url = "github:terranix/terranix";
        };
    };
    body = ''
      Two web hosts, one app on Kubernetes, and its DNS record in the cloud.
      All of it comes from one fleet; each tool gets its output from a sink.

      ${d.file ./_files/deploy.nix "modules/deploy.nix"}

      ## colmena and deploy-rs

      ${d.std.lib.colmena} writes one node per host from the `nixos` sink, here next to ${d.std.lib.nixos} in the same `into.out`.
      It writes only that host's node: the hive's `meta` is fleet-wide, so the fleet sets it once at the root:

      ${d.output "nix eval .#colmena (modules read back)" hive}

      ${d.std.lib.deployRs} works on built configurations, so call it in `flake.nix` with the `nixosConfigurations` that `yen.mkFlake` returns and the `activate` function of deploy-rs:

      ${d.nix ''
        deploy = std.lib.deployRs {
          configurations = self.nixosConfigurations;
          activate = deploy-rs.lib.x86_64-linux.activate.nixos;
          hostname = name: _: "''${name}.example.com";
        };
      ''}

      ${d.output "deploy.nodes" deployRs.deploy.nodes}

      ## Kubernetes and Terraform

      ${d.std.lib.k8s} and ${d.std.lib.terranix} build `k8sConfigurations.<name>` and `terraformConfigurations.<name>` from their sinks, with the builder you pass (nixidy and terranix here).
      One aspect writes both the deployment and the DNS record of each app:

      ${d.output "modules given to nixidy and terranix for shop" shop}

      ## Flake inputs declared where they are used

      ${d.std.lib.flakeFile} hands every entry of a sink to a writer.
      Here aspects name the inputs they need, and the writer merges them, ready to render into `flake.nix`:

      ${d.output "nix eval .#flakeInputs" res.out.flakeInputs}

      Next, see the other targets in [NixOS, macOS, Kubernetes & Terraform](/std/machines-and-targets/).
    '';
  };
}
