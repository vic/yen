{ yen, ... }:
{
  yen.host.api = {
    env = yen.env.prod;
    use = [ yen.aspects.debug ];
  };
}
