# `cache` now warms itself from `api`, and `api` still waits for `cache`.
{ yen, ... }:
{
  yen.workload.cache.after = [ yen.workload.api ];
}
