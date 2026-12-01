# Two rushed records: a CNAME with a typo in its target, and an A record without an address.
{ yen, ... }:
{
  yen.record.docs = {
    zone = yen.zone.example;
    type = yen.rtype.CNAME;
    target = "ww.example.com.";
  };
  yen.record.api = {
    zone = yen.zone.example;
    type = yen.rtype.A;
  };
}
