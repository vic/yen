{ yen, ... }:
let
  b = builtins;
in
{
  # Consumer 1: Claude Code reads `aiMcp` and `aiRules` into its own Home Manager config.
  yen.aspects.claude-code = {
    at = yen.kinds.user;
    cycle =
      { aiMcp, aiRules, ... }:
      {
        hm.home.file = {
          ".claude/mcp.json".text = b.toJSON { mcpServers = aiMcp; };
          ".claude/CLAUDE.md".text = b.concatStringsSep "\n" aiRules;
        };
      };
  };

  # Consumer 2: Codex reads the EXACT same sinks with zero coupling to `claude-code` or feature modules.
  yen.aspects.codex-cli = {
    at = yen.kinds.user;
    cycle =
      { aiMcp, aiRules, ... }:
      {
        hm.home.file = {
          ".codex/mcp.json".text = b.toJSON { servers = aiMcp; };
          ".codex/AGENTS.md".text = b.concatStringsSep "\n" aiRules;
        };
      };
  };
}
