# Behavior: Decoupling producers from consumers with tool-agnostic shared sinks.
{
  yen,
  yenPkg,
  std,
  ...
}:
let
  b = builtins;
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
  files = res.out.hm.laptop.alice.home.file;
  homelabKeys = res.out.nixos.homelab.users.users.alice.openssh.authorizedKeys.keys or [ ];
in
{
  yen.page.shared-sinks = {
    title = "Write Once, Target Multiple Tools";
    section = yen.section.behavior;
    target = "docs/shared-sinks.md";
    order = 35;
    summary = "Declare capabilities like AI MCP servers, coding rules, or service endpoints once into shared sinks and let independent tools consume them with zero coupling.";
    checks = {
      eval-ok = res.ok;
      both-tools-got-both-mcps =
        files.".claude/mcp.json".text != ""
        && files.".codex/mcp.json".text != ""
        && b.match ".*github-mcp-server.*" files.".claude/mcp.json".text != null
        && b.match ".*postgres-mcp.*" files.".codex/mcp.json".text != null;
      both-tools-got-rules =
        files.".claude/CLAUDE.md".text == files.".codex/AGENTS.md".text
        && b.match ".*Never force-push main.*" files.".claude/CLAUDE.md".text != null;
      sibling-host-got-key = homelabKeys == [ "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAliceWorkstation" ];
    };
    body = ''
      When multiple tools consume the same configuration — such as MCP servers and coding rules shared between Claude Code and Codex, or service routes shared between Caddy and Prometheus — putting a **shared sink** in the middle keeps producers and consumers completely decoupled:
      - **Producers** (your feature modules) emit data once into a neutral sink (`aiMcp`, `aiRules`, `endpoints`, `backupJobs`).
      - **Consumers** (each tool adapter) read the reduced sink and render their own config format.
      - Adding a third tool never touches any feature module, and opting out of one tool (`drop = [ yen.aspects.codex-cli ]`) leaves the other untouched.

      ## 1. Define shared sinks and emit from features

      ${d.file ./_files/sinks.nix "modules/ai/sinks.nix"}

      ## 2. Plug in independent tool consumers

      Neither `claude-code` nor `codex-cli` knows about `git-mcp` or `postgres-mcp`, and neither knows about the other.

      ${d.file ./_files/consumers.nix "modules/ai/consumers.nix"}

      Inspect the Home Manager files generated for Alice:

      ${d.output "nix eval .#hm.laptop.alice.home.file" files}

      ## 3. Share between hosts

      Two hosts can share data the same way using a sink on `yen.kinds.root`. The sink sits on `root` because `root` is the ancestor both hosts share; a sink on the `host` kind gives each host its own copy, so `homelab` would read an empty list.

      ${d.file ./_files/hosts.nix "modules/hosts.nix"}

      Inspect the authorized keys generated for `homelab`:

      ${d.output "nix eval .#nixos.homelab.users.users.alice.openssh.authorizedKeys.keys" homelabKeys}

      ## Where this pattern shines

      - **AI coding assistants**: share `aiMcp`, `aiSkills`, `aiAgents`, and `aiRules` across Claude Code, Codex, Antigravity, or OpenCode.
      - **Web & observability**: emit service routes once; let Caddy generate reverse proxies and Prometheus generate scrape targets from the same sink.
      - **Security & persistence**: ${d.std.modules.resources} uses this exact pattern for `unfree`, `firewall`, `persist`, and `secrets` (see [Bubbling `unfree`, Firewall, Secrets & Persist](/std/resources-protocol/)).

      Next, see how Yen lets you mix fleet fields with `pkgs` and `config` without `specialArgs` in [Mixing Fleet Data with `pkgs` and `config`](/behavior/args-and-flake-outputs/).
    '';
  };
}
