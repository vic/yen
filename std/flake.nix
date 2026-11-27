{
  description = "Yen standard library: multi-platform machines, resource protocol, target builders, and real kits (zero external inputs)";

  outputs =
    inputs:
    let
      b = builtins;
      yen =
        if b.pathExists (inputs.self.sourceInfo + "/default.nix") then
          import inputs.self.sourceInfo
        else
          import ./..;
      std = import ./default.nix yen;
    in
    std
    // {
      tests = import ./tests.nix { inherit yen std; };
    };
}
