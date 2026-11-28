{ yen, ... }:
{
  yen.env.prod.domain = "example.com";
  yen.env.lab.domain = "lab.example.com";

  yen.host.db.env = yen.env.prod;
  yen.host.web = {
    env = yen.env.prod;
    db = yen.host.db;
  };
  yen.host.box.env = yen.env.lab;
}
