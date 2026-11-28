# Recipes: Guests inside hosts (`intoParent`) and cross-host mesh config via Tree Driver.
{
  yen,
  yenPkg,
  ...
}:
let
  d = yen.helpers.docs;
  res = yenPkg.eval ./_files;
in
{
  yen.page.guests-and-cross-host = {
    title = "Guests Inside Hosts & Cross-Host Mesh";
    section = yen.section.recipes;
    target = "docs/guests-and-cross-host.md";
    order = 30;
    summary = "Forward container/VM configs upward into their host and build cross-host peer tables without evaluation recursion.";
    checks = {
      eval-ok = res.ok;
      box1-got-both-guests =
        res.out.containers.box1.web == [ "nginx" ] && res.out.containers.box1.db == [ "postgres" ];
      box1-knows-box2-only = res.out.mesh.box1 == { box2 = "192.0.2.11"; };
      box2-knows-box1-only = res.out.mesh.box2 == { box1 = "192.0.2.10"; };
    };
    body = ''
      Two patterns come up in every multi-machine fleet.
      One runs containers or microVMs inside a host.
      The other builds peer lists (`knownHosts`, WireGuard peers, Syncthing IDs) from other hosts.
      In Yen, both stay clean and recursion-free:

      - **Guests inside hosts:** a `guest` spawns under its `host` via `pointing` and forwards its `services` (or `nixos`) sink upward via `intoParent.containers`.
      - **Cross-host facts:** a ${d.cyclejs} aspect requests `{ instances = yen.kinds.host; }` from the Tree Driver and filters out itself with `yen.lib.same`.

      ${d.file ./_files/fleet.nix "modules/fleet.nix"}

      ${d.file ./_files/mesh.nix "modules/mesh.nix"}

      Inspect the host containers and peer mesh map with `nix eval`:

      ${d.sh ''
        nix eval .#containers
        nix eval .#mesh
      ''}

      ${d.output "nix eval .#containers + .#mesh" res.out}

      With `std.lib.microvmGuest` and `std.lib.nixos` wired, one `sudo nixos-rebuild switch --flake .#box1` builds both `box1` and its guests.

      Next, model encrypted secrets as typed data and share evaluated `pkgs` across hosts in [Secrets as Data & Shared `pkgs`](/recipes/secrets-and-shared-pkgs/).
    '';
  };
}
