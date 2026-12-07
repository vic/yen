# Mesh, deploy-user, hardening, replicated workloads, Caddy ingress, and scoped secrets.
{ yen, ... }:
{
  yen.assemblies.mesh = yen.kits.tailscale {
    peer = {
      at = yen.kinds.host;
      settings = {
        hostPrefix = "prod-";
        openFirewall = true;
        trustInterface = true;
        enableResolved = true;
      };
    };
  };

  yen.assemblies.ssh = yen.kits.sshd {
    server = {
      at = yen.kinds.host;
      settings.settings = {
        PasswordAuthentication = false;
        KbdInteractiveAuthentication = false;
        PermitRootLogin = "no";
      };
    };
  };

  yen.assemblies.deploy = yen.kits.deploy-user {
    target = {
      at = yen.kinds.host;
      settings.authorizedKeys = [
        "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAI-replace-with-operator-key"
      ];
    };
  };

  yen.assemblies.hardening-internal = yen.kits.hardening {
    machine = {
      at = [
        yen.host.db
        yen.host.app
      ];
      settings = {
        blockImds = true;
        encryptedSwapOnly = true;
        kernelNetwork = true;
        zramSwap = true;
        denyPublicTcp = true;
      };
    };
  };

  yen.assemblies.hardening-edge = yen.kits.hardening {
    machine = {
      at = yen.host.edge;
      settings = {
        blockImds = true;
        encryptedSwapOnly = true;
        kernelNetwork = true;
        zramSwap = true;
        denyPublicTcp = false;
      };
    };
  };

  yen.assemblies.disks = yen.kits.disko {
    machine = {
      at = yen.kinds.host;
      settings = {
        file = ../disko.nix;
        strict = true;
      };
    };
  };

  yen.assemblies.db = yen.kits.postgres {
    server = {
      at = yen.host.db;
      settings = {
        databases = [ "app" ];
        openFirewall = false;
      };
    };
    client = {
      at = yen.host.app;
      settings.envVar = "DATABASE_URL";
    };
  };

  yen.assemblies.api = yen.kits.replicated {
    worker = {
      at = yen.host.app;
      settings = {
        basePort = 3000;
        replicas = 3;
        balanceInterface = "tailscale0";
        harden = true;
        mkUnit =
          { index, port, ... }:
          {
            description = "API replica ${toString index}";
            wantedBy = [ "multi-user.target" ];
            after = [ "network.target" ];
            serviceConfig.ExecStart = "/bin/true --port ${toString port}";
          };
      };
    };
  };

  yen.assemblies.files = yen.kits.replicated {
    worker = {
      at = yen.host.app;
      settings = {
        basePort = 5000;
        replicas = 2;
        containerPort = 5000;
        containerHostNetwork = false;
        balanceInterface = "tailscale0";
        mkContainer =
          { port, ... }:
          {
            image = "ghcr.io/example/files:1";
            environment.PORT = toString port;
          };
      };
    };
  };

  yen.assemblies.web = yen.kits.replicated {
    worker = {
      at = yen.host.edge;
      settings = {
        basePort = 8080;
        replicas = 1;
        harden = true;
        mkUnit =
          { port, ... }:
          {
            description = "Web frontend on ${toString port}";
            wantedBy = [ "multi-user.target" ];
            serviceConfig.ExecStart = "/bin/true --port ${toString port}";
          };
      };
    };
  };

  yen.assemblies.ingress = yen.kits.caddy {
    edge = {
      at = yen.host.edge;
      settings = {
        domain = "app.example.org";
        email = "ops@example.org";
        openFirewall = true;
      };
    };
    backend = {
      at = [
        yen.host.app
        yen.host.edge
      ];
      settings.routes = [
        {
          machine = yen.host.app;
          port = 3000;
          pathPrefix = "/api";
          stripPrefix = true;
        }
        {
          machine = yen.host.app;
          port = 5000;
          pathPrefix = "/files";
        }
        {
          machine = yen.host.edge;
          port = 8080;
        }
      ];
    };
  };

  yen.aspects.db-secrets = {
    at = [
      yen.host.db
      yen.host.app
    ];
    secrets.postgres-creds = { };
  };

  yen.aspects.jwt-secrets = {
    at = [
      yen.host.app
      yen.host.edge
    ];
    secrets.jwt = { };
  };

  yen.aspects.mesh-secrets = {
    at = yen.kinds.host;
    secrets.tailscale-authkey = { };
  };

  yen.assemblies.secrets = yen.kits.agenix {
    host = {
      at = yen.kinds.host;
      settings.hostKeys = [
        {
          machine = yen.host.db;
          publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIDB_REPLACE_KEY";
        }
        {
          machine = yen.host.app;
          publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAPP_REPLACE_KEY";
        }
      ];
    };
    vault = {
      at = yen.root;
      settings.operators = [
        "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOP_REPLACE_KEY"
      ];
    };
  };
}
