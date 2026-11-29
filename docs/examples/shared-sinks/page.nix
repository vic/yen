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
    };
    body = ''
      In a typical Nix config, every time you adopt a second tool that needs the same data, you end up duplicating definitions.
      You configure MCP servers and coding rules for Claude Code, then copy the same list for Codex or Cursor.
      Or you list your web services once for Caddy and a second time for Prometheus.

      Yen removes that coupling by putting a **shared sink** in the middle:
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

      ## Where this pattern shines

      - **AI coding assistants**: share `aiMcp`, `aiSkills`, `aiAgents`, and `aiRules` across Claude Code, Codex, Antigravity, or OpenCode.
      - **Web & observability**: emit service routes once; let Caddy generate reverse proxies and Prometheus generate scrape targets from the same sink.
      - **Security & persistence**: `std.modules.resources` uses this exact pattern for `unfree`, `firewall`, `persist`, and `secrets` (see [Bubbling `unfree`, Firewall, Secrets & Persist](/std/resources-protocol/)).

      Next, see how Yen lets you mix fleet fields with `pkgs` and `config` without `specialArgs` in [Mixing Fleet Data with `pkgs` and `config`](/behavior/args-and-flake-outputs/).
    '';
  };
}
