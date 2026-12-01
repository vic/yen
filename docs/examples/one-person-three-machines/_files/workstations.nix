# Ana works on a NixOS laptop, a Mac, and a cloud shell. One set of aspects configures all three.
{
  inputs,
  yen,
  std,
  ...
}:
{
  imports = [ std.modules.all ];

  yen.user.ana = { };
  yen.host.laptop = {
    system = yen.system.x86_64-linux;
    users = [ yen.user.ana ];
  };
  yen.mac.studio.users = [ yen.user.ana ];
  # A standalone Home Manager home on a machine Yen does not manage.
  yen.home."ana@cloud-shell".user = yen.user.ana;

  # ── Turn sinks into flake outputs ──
  yen.kinds.host.sinks.nixos.into.out = std.lib.nixos {
    from = yen.kinds.host.sinks.nixos;
    builder = inputs.nixpkgs.lib.nixosSystem;
  };
  yen.kinds.mac.sinks.darwin.into.out = std.lib.darwin {
    from = yen.kinds.mac.sinks.darwin;
    builder = inputs.nix-darwin.lib.darwinSystem;
  };
  yen.kinds.home.sinks.hm.into.out = std.lib.homeManager {
    from = yen.kinds.home.sinks.hm;
    builder = inputs.home-manager.lib.homeManagerConfiguration;
    pkgs = system: inputs.nixpkgs.legacyPackages.${system};
  };
  # A user's `hm` modules on a NixOS host become `home-manager.users.<name>` there.
  yen.kinds.user.sinks.hm.intoParent.nixos = std.lib.hmIntoHost { from = yen.kinds.user.sinks.hm; };
  # `persist`, `unfree`, and `overlays` requests become real NixOS modules.
  yen.kinds.host.sinks = {
    persist.into.nixos = std.lib.persistModule { from = yen.kinds.machine.sinks.persist; };
    unfree.into.nixos = std.lib.nixpkgsModule {
      unfreeFrom = yen.kinds.place.sinks.unfree;
      overlaysFrom = yen.kinds.place.sinks.overlays;
    };
  };

  # ── What Ana wants, wherever she is ──
  yen.aspects.git = {
    at = yen.kinds.user;
    hm.programs.git.enable = true;
  };
  yen.aspects.home-git = {
    at = yen.kinds.home;
    hm.programs.git.enable = true;
  };
  yen.aspects.vscode = {
    at = yen.user.ana;
    unfree = [ "vscode" ];
  };
  yen.aspects.docker = {
    at = yen.host.laptop;
    nixos.virtualisation.docker.enable = true;
    persist.directories = [ "/var/lib/docker" ];
    overlays = _final: prev: { docker = prev.docker_27; };
  };
  yen.aspects.mac-dock = {
    at = yen.kinds.mac;
    darwin.system.defaults.dock.autohide = true;
  };

  # ── Her Neovim, built once per system as a package ──
  yen.kinds.editor = {
    fields.system = yen.kinds.system;
    sinks.nvim = {
      reduce = yen.reduce.modules;
      into.out = std.lib.nvf {
        from = yen.kinds.editor.sinks.nvim;
        builder = inputs.nvf.lib.neovimConfiguration;
        pkgs = system: inputs.nixpkgs.legacyPackages.${system};
      };
    };
  };
  yen.kinds.root.spawns.editor = _: yen.editor;
  yen.editor.ana-linux.system = yen.system.x86_64-linux;
  yen.editor.ana-mac.system = yen.system.aarch64-darwin;
  yen.aspects.nvim-lsp = {
    at = yen.kinds.editor;
    nvim.vim.lsp.enable = true;
  };
}
