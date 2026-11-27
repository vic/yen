{
  description = "Yen agent governance surface: staging, ref grants, trust floor, counterfactuals, and patch programs (zero external inputs)";

  outputs =
    inputs:
    let
      b = builtins;
      yen =
        if b.pathExists (inputs.self.sourceInfo + "/default.nix") then
          import inputs.self.sourceInfo
        else
          import ./..;
      agent = import ./default.nix yen;
    in
    agent
    // {
      tests = import ./tests.nix { inherit yen agent; };
    };
}
