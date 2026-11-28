{ yen, ... }:
{
  yen.host.node1.addr = "192.0.2.20";
  yen.aspects.base = {
    at = yen.kinds.host;
    tags = "managed";
  };
}
