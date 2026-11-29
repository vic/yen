# Model: Declarative user membership, nested disks, and how Yen builds the placement tree.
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
  yen.page.scopes-and-spawns = {
    title = "Organizing Hosts, Users & Sub-Resources";
    section = yen.section.model;
    target = "docs/scopes-and-spawns.md";
    order = 30;
    summary = "Provision users across matching hosts automatically, model nested disks under hosts, and understand Yen's placement tree.";
    checks = {
      eval-ok = res.ok;
      alice-only-on-prod = res.out.nixos.web.users.users.alice.isNormalUser && !(res.out.nixos ? lab);
      nested-disk-mounted = res.out.nixos.web.fileSystems."/mnt/data".fsType == "xfs";
    };
    body = ''
      In a multi-host NixOS repo, onboarding a new engineer or adding a production server means editing `users.users` across ten host files.
      Mounting extra disks means repeating boilerplate `fileSystems` blocks per machine.

      Yen models your fleet as a tree of active placements (called **scopes**), such as `host:web/user:alice` or `host:web/disk:data`.
      Parent kinds attach children with `spawns`, and any child feature automatically emits into its parent host's `nixos` config.

      ${d.file ./_files/fleet.nix "modules/schema.nix"}

      Now declare two hosts and let Alice target every production host with a single selector.
      Add a nested `disk.data` right inside `yen.host.web`.

      ${d.file ./_files/data.nix "modules/data.nix"}

      Inspect the generated NixOS config for `web`:

      ${d.sh ''
        nix eval .#yen.ok
        nix eval .#nixos.web
      ''}

      ${d.output "nix eval .#nixos.web" res.out.nixos.web}

      ## Three ways to attach children (`spawns`)

      - **List on the parent** (default in `std.modules.machines`): `yen.host.laptop.users = [ yen.user.alice ];`.
      - **Selector on the child (`yen.lib.matching`)**: shown above — `alice` joins every `prod` host automatically when you add new servers.
      - **Back-pointer on the child (`yen.lib.pointing`)**: used by `guest` and standalone `home` (`yen.guest.api.on = yen.host.box;`) so each guest or home names the host it runs on.
      - **Nested kinds (`kinds.disk`)**: scoped strictly to their parent host (`yen.host.web.disk.data`), ideal for disks, network interfaces, or host-local services.

      Next, stop fighting `lib.mkDefault` and `lib.mkForce` in [No More `mkForce` Wars](/model/queried-not-merged/).
    '';
  };
}
