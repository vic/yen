# A second team also writes an SOA for `example`, and a second mail policy.
{ yen, ... }:
{
  yen.aspects.marketing-dns = {
    at = yen.zone.example;
    soa = "ns1.marketing.example. admin.marketing.example. 1 3600 600 86400 60";
    mx = "20 mx.marketing.example.";
  };
}
