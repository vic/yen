# Multi-host mesh fleet: Tailscale, Caddy ingress, kernel-balanced replicas, hardening, and scoped Agenix secrets.
{
  yen,
  std,
  ...
}:
{
  imports = [
    std.modules.all
    std.kits.tailscale
    std.kits.caddy
    std.kits.replicated
    std.kits.agenix
    std.kits.deploy-user
    std.kits.hardening
  ];

  yen.host.db = {
    addr = "prod-db";
    system = yen.system.x86_64-linux;
  };
  yen.host.app = {
    addr = "prod-app";
    system = yen.system.x86_64-linux;
  };
  yen.host.edge = {
    addr = "prod-edge";
    system = yen.system.x86_64-linux;
  };

  # Private mesh and least-privilege deploy account on every host.
  yen.assemblies.mesh = yen.kits.tailscale {
    peer = {
      at = yen.kinds.host;
      settings = {
        hostPrefix = "prod-";
        openFirewall = true;
        trustInterface = true;
      };
    };
  };

  yen.assemblies.deploy = yen.kits.deploy-user {
    target = {
      at = yen.kinds.host;
      settings.authorizedKeys = [ "ssh-ed25519 AAAAC3Nza-operator" ];
    };
  };

  # Internal hosts refuse public TCP ports; edge allows HTTP/HTTPS only.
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

  # Three systemd API replicas + two OCI container replicas balanced by kernel nftables.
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
            serviceConfig.ExecStart = "/bin/api --port ${toString port}";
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
        mkContainer =
          { port, ... }:
          {
            image = "ghcr.io/example/files:1";
            environment.PORT = toString port;
          };
      };
    };
  };

  # Co-located web backend on `edge` resolves to `127.0.0.1:8080` in Caddy.
  yen.assemblies.web = yen.kits.replicated {
    worker = {
      at = yen.host.edge;
      settings = {
        basePort = 8080;
        replicas = 1;
        mkUnit =
          { port, ... }:
          {
            serviceConfig.ExecStart = "/bin/web --port ${toString port}";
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

  # Secrets declared on consumers; `agenix` vault derives per-secret recipients.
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

  yen.assemblies.secrets = yen.kits.agenix {
    host = {
      at = yen.kinds.host;
      settings.hostKeys = [
        {
          machine = yen.host.db;
          publicKey = "ssh-ed25519 db-host-key";
        }
        {
          machine = yen.host.app;
          publicKey = "ssh-ed25519 app-host-key";
        }
      ];
    };
    vault = {
      at = yen.root;
      settings.operators = [ "ssh-ed25519 operator-key" ];
    };
  };
}
