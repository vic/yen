# Guide: Kinds, `extends` inheritance, data-only enum kinds, and `types.derive`.
{
  yen,
  yenPkg,
  ...
}:
let
  res = yenPkg.eval (
    {
      yen,
      types,
      reduce,
      ...
    }:
    {
      yen.kinds.gpu = { };
      yen.gpu.amd = { };
      yen.gpu.nvidia = { };

      yen.kinds.machine = {
        fields = {
          gpu = types.maybe yen.kinds.gpu;
          label = types.derive types.str (m: "node-${m.name}");
        };
        sinks.tags = {
          reduce = reduce.set;
          into.out =
            { machine, tags, ... }:
            {
              tags.${machine.name} = tags;
            };
        };
      };

      yen.kinds.host.extends = yen.kinds.machine;
      yen.kinds.mac.extends = yen.kinds.machine;

      yen.kinds.root.spawns = {
        host = _: yen.host;
        mac = _: yen.mac;
      };

      yen.host.rig.gpu = yen.gpu.nvidia;
      yen.mac.book = { };

      yen.aspects.all-machines = {
        at = yen.kinds.machine;
        tags = { machine, ... }: machine.label;
      };

      yen.aspects.nvidia-driver = {
        at = yen.kinds.machine.where { gpu = yen.gpu.nvidia; };
        tags = "nvidia";
      };
    }
  );
in
{
  yen.page.kinds-and-extends = {
    title = "Kinds, Inheritance, and Ref-Typed Enums";
    section = yen.section.guide;
    target = "docs/kinds-and-extends.md";
    order = 20;
    summary = "Model domain hierarchies with `extends` and replace string enums with data-only kinds.";
    checks = {
      eval-ok = res.ok;
      rig-inherited-and-matched =
        res.out.tags.rig == [
          "node-rig"
          "nvidia"
        ];
      book-inherited = res.out.tags.book == [ "node-book" ];
    };
    body = ''
      ## Ref-typed enums (zero strings)

      Instead of writing `gpu = "nvidia"`, declare a data-only kind with no `spawns` entry:

      ```nix
      yen.kinds.gpu = { };
      yen.gpu.amd = { };
      yen.gpu.nvidia = { };
      ```

      Now `yen.gpu.nvidia` is a checked first-class reference — typos fail immediately at evaluation time with Levenshtein suggestions.

      ## Kind inheritance with `extends`

      `yen.kinds.host.extends = yen.kinds.machine;` inherits every field and sink from `machine`, and makes `at = yen.kinds.machine` match `host`, `mac`, and any other sub-kind uniformly.
    '';
  };
}
