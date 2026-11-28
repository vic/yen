{ yen, ... }:
{
  yen.host.web = {
    env = yen.env.prod;
    order = -1; # Evaluates before sibling hosts
    disk.nvme.sizeGb = 500;
  };
  yen.host.lab.env = yen.env.dev;

  # `alice` spawns automatically under every production host
  yen.user.alice.hosts = yen.kinds.host.where { env = yen.env.prod; };

  yen.aspects.disk-report = {
    at = yen.kinds.host.disk;
    notes = { disk, ... }: "${disk.name}:${toString disk.sizeGb}GB";
  };

  yen.aspects.user-report = {
    at = yen.kinds.user;
    notes = { user, ... }: "user:${user.name}";
  };
}
