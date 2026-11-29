# Model: Typed inventory, checked ref enums, and kind inheritance (`extends`).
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
  yen.page.kinds-and-extends = {
    title = "Typed Inventory & Ref Enums";
    section = yen.section.model;
    target = "docs/kinds-and-extends.md";
    order = 10;
    summary = "Replace fragile string tags with checked Nix references and share fields across NixOS and macOS with `extends`.";
    checks = {
      eval-ok = res.ok;
      rig-got-nvidia-and-common =
        res.out.nixos.rig.services.xserver.videoDrivers == [ "nvidia" ]
        && res.out.nixos.rig.networking.hostName == "rig";
      book-got-common-darwin =
        res.out.darwin.book.networking.hostName == "book" && !(res.out.darwin.book ? services);
    };
    body = ''
      In a typical NixOS repo, machines carry string tags like `gpu = "nvidia"` and modules check `lib.mkIf (host.gpu == "nvida")`.
      One typo silently turns off your GPU driver without a single warning.

      Yen replaces string tags with checked references.
      Declare a tiny empty kind (`yen.kinds.gpu = { };`) and list its valid values (`yen.gpu.nvidia`, `yen.gpu.amd`, `yen.gpu.apple`).
      Now a mistyped reference fails immediately at evaluation time.

      ## Sharing fields across Linux and macOS (`extends`)

      In `std.modules.all`, both `host` (NixOS) and `mac` (nix-darwin) inherit from `machine` via `extends = yen.kinds.machine;`.
      Adding one field to `machine` automatically gives every Linux host and MacBook that field.

      ${d.file ./_files/model.nix "modules/model.nix"}

      Now write one aspect on `yen.kinds.machine` for shared Nix settings (emitting to `os`, which forwards to both `nixos` and `darwin`), and a second aspect that fires only when `gpu = yen.gpu.nvidia`.

      ${d.file ./_files/machines.nix "modules/machines.nix"}

      Inspect both generated configs with `nix eval`:

      ${d.sh ''
        nix eval .#yen.ok
        nix eval .#nixos.rig
        nix eval .#darwin.book
      ''}

      ${d.output "nix eval .#nixos + .#darwin" res.out}

      ## Defining your own custom kinds

      You are not limited to `host` and `mac`.
      Any domain object (a `cluster`, a `service`, a `router`, or a `team`) can be a kind with its own fields and inheritance:

      ${d.nix ''
        yen.kinds.cluster.fields.region = types.str;
        yen.kinds.gpuHost = {
          extends = yen.kinds.host;
          fields.vramGb = types.int;
        };
      ''}

      - **Compare references with `yen.lib.same a b`**, never raw string equality.
      - **Zero string tags**: use data-only kinds for environments, GPUs, form factors, and architectures so every typo fails closed.

      Next, validate every field and redact secrets automatically in [Validation, Defaults & Redacted Secrets](/model/types-and-defaults/).
    '';
  };
}
