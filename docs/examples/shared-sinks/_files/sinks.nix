{
  yen,
  std,
  reduce,
  ...
}:
{
  imports = [ std.modules.all ];

  # Tool-agnostic shared sinks on `user`: features emit here once without knowing which AI tool reads them.
  yen.kinds.user.sinks = {
    aiMcp = {
      reduce = reduce.merge;
      allowOrphan = true;
    };
    aiRules = {
      reduce = reduce.list;
      allowOrphan = true;
    };
  };

  yen.user.alice.email = "alice@example.org";
  yen.host.laptop.users = [ yen.user.alice ];

  # Feature modules emit MCP servers and coding rules once into the shared sinks.
  yen.aspects.git-mcp = {
    at = yen.kinds.user;
    aiMcp.github.command = "github-mcp-server";
    aiRules = "Never force-push main.";
  };

  yen.aspects.postgres-mcp = {
    at = yen.kinds.user;
    aiMcp.postgres.command = "postgres-mcp";
    aiRules = "Run schema checks before migrations.";
  };
}
