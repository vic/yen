# A rushed change: `ml` lands on the already busy n1.
{ yen, ... }:
{
  yen.workload.ml = {
    on = yen.node.n1;
    millicores = 2000;
  };
}
