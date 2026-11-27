{
  description = "Non-NixOS targets (JSON/Caddy/Terraform-style multi-service config) via pure Yen";

  inputs.yen.url = "github:vic/yen";

  outputs = inputs: inputs.yen.mkFlake { inherit inputs; } ./modules;
}
