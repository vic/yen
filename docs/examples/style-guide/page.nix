# Project: Practical style guide for clean, fast, maintainable Yen fleets.
{
  yen,
  yenPkg,
  std,
  ...
}:
let
  d = yen.helpers.docs;
  res = yenPkg.eval {
    args = {
      inherit std;
    };
    modules = [
      ./_files
      d.stdOut
    ];
  };
in
{
  yen.page.style-guide = {
    title = "Idiomatic Yen Style";
    section = yen.section.project;
    target = "docs/style-guide.md";
    order = 10;
    summary = "Practical habits that keep multi-host Yen fleets readable, fast to evaluate, and typo-proof.";
    checks = {
      eval-ok = res.ok;
      both-prod-hosts-got-ssh =
        res.out.nixos.web.services.openssh.enable && res.out.nixos.db.services.openssh.enable;
      peers-computed = res.out.peers.web == [ "db" ] && res.out.peers.db == [ "web" ];
      nested-aspects-active = res.active."net.firewall"."host:web" && res.active."user.gui"."host:web";
    };
    body = ''
      A few small habits make a huge difference once a fleet grows past five hosts:

      1. **Refs over strings**: declare empty enum kinds (`yen.kinds.env = {}; yen.env.prod = {};`) instead of string tags, and compare references with `yen.same`.
      2. **Split reusable features from personal hosts**: put generic aspects, kits, and shared sinks in a reusable folder (or flake), and keep personal hostnames, users, and overrides in `./modules`.
      3. **Query `tree.instances` directly in `cycle`**: call `tree.instances yen.kinds.host` (or `tree.select { ... }`) without legacy `tree = [ ... ]` echo boilerplate (removed in 2.0).
      4. **Group related features with nested aspects**: organize features as `yen.aspects.net.firewall` (safe even when `firewall` is a sink name) or `yen.aspects.user.aspects.gui`.
      5. **One `let` per file, zero `with` or `rec`**: qualify `b = builtins;` at the top and avoid `with pkgs;` so every identifier is obvious to read and refactor.

      ${d.file ./_files/idiomatic.nix "modules/idiomatic.nix"}

      ${d.output "nix eval .#nixos + .#peers" res.out}

      For contributor rules and test commands for Yen itself, see [Contributing](/project/contributing/).
    '';
  };
}
