{
  description = "Composable homelab kits & assemblies powered by Yen Datalog invariants";

  inputs = {
    yen.url = "github:vic/yen";
    yen-std.url = "github:vic/yen?dir=std";
  };

  outputs = inputs: inputs.yen.mkFlake { inherit inputs; } ./modules;
}
