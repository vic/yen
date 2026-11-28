{ yen, ... }:
{
  yen.host.rig.gpu = yen.gpu.nvidia;
  yen.mac.book = { };

  # Matches BOTH `host` and `mac`, and `{ machine, ... }:` fills automatically
  yen.aspects.all-machines = {
    at = yen.kinds.machine;
    tags = { machine, ... }: machine.label;
  };

  yen.aspects.nvidia-driver = {
    at = yen.kinds.machine.where { gpu = yen.gpu.nvidia; };
    tags = "nvidia";
  };
}
