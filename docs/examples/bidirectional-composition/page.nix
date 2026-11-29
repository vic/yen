# Behavior: Bidirectional host <-> user wiring and `wall = true` isolation for standalone Home Manager.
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
  yen.page.bidirectional-composition = {
    title = "Host ↔ User Wiring & Walled Homes";
    section = yen.section.behavior;
    target = "docs/bidirectional-composition.md";
    order = 30;
    summary = "Let embedded users request NixOS services upward and read host state downward, while keeping standalone Home Manager walled off.";
    checks = {
      eval-ok = res.ok;
      embedded-user-enabled-docker = res.out.nixos.laptop.virtualisation.docker.enable;
      wall-blocked-standalone-os-leak = !(res.out.nixos.laptop ? services);
      embedded-user-got-alias-and-osconfig =
        res.out.hm.laptop.alice.programs.zsh.shellAliases.d == "docker"
        && res.out.hm.laptop.alice.home.sessionVariables.HOST_NAME == "laptop";
      standalone-home-read-osconfig =
        res.out.home."alice@laptop".home.sessionVariables.HOST_NAME == "laptop"
        && res.out.home."alice@laptop".programs.git.enable;
    };
    body = ''
      Desktop configurations naturally flow in two directions:
      - A **user** feature (like Docker or 1Password) can enable its matching daemon on the **host** (${d.std.sinks.machine.nixos}) while configuring shell aliases in Home Manager.
      - User features can read **host** facts downward (like hostname or Wayland flags).
      - Meanwhile, a **standalone** `home-manager` profile (on macOS, WSL, or a shared server) stays cleanly isolated from OS-level ${d.std.sinks.machine.nixos} sinks.

      Yen solves all three with ${d.cyclejs}-style dataflow built into ${d.std.modules.all}.

      ${d.file ./_files/fleet.nix "modules/fleet.nix"}

      Look at the four aspects in `aspects.nix`:
      1. `publish-host-info` exposes host facts via `osConfig` so any child user or standalone home can read them.
      2. `user-docker` lives on `yen.user.alice`, yet enables `virtualisation.docker` upward on `laptop` and sets Alice's `d` alias in Home Manager together.
      3. `shell-env` runs on both embedded `user` and standalone `home` (`alice@laptop`), reading `osConfig.hostName` downward in both places.
      4. `standalone-profile` tries to emit `PermitRootLogin = "yes"` onto ${d.std.sinks.machine.nixos}. Because ${d.std.modules.machines} sets `wall = true` on `home`, Yen blocks that OS leak cleanly at the boundary.

      ${d.file ./_files/aspects.nix "modules/aspects.nix"}

      Inspect the evaluated NixOS, embedded Home Manager, and standalone Home Manager outputs:

      ${d.output "nix eval .#nixos + .#hm + .#home" res.out}

      ## How walls work (`wall = true` + `passUp`)

      When you define a custom kind that should never modify its parent host, set `wall = true` and list the only sinks allowed past the wall in `passUp`:

      ${d.nix ''
        yen.kinds.home = {
          extends = yen.kinds.place;
          wall = true;
          passUp = [ yen.kinds.root.sinks.out ];
        };
      ''}

      Next, see how shared sinks let you declare capabilities once and target multiple tools with zero coupling in [Write Once, Target Multiple Tools](/behavior/shared-sinks/).
    '';
  };
}
