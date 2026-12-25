# yen-cert-check: the Lean 4 checker of Yen verdicts (Main.lean), compiled.
# Its build is also the proof check: Lake elaborates every theorem with zero Mathlib,
# and checkPhase runs Examples.lean (accepted and mutant certificates) and fails when
# any theorem depends on `sorryAx`.
{
  lib,
  stdenv,
  lean4,
}:
stdenv.mkDerivation {
  pname = "yen-cert-check";
  version = "1.0.0";
  src = lib.cleanSource ./.;
  nativeBuildInputs = [ lean4 ];
  buildPhase = "HOME=$TMPDIR lake build yen-cert-check";
  doCheck = true;
  checkPhase = ''
    axioms=$(HOME=$TMPDIR lake env lean Examples.lean)
    echo "$axioms"
    if grep -q sorryAx <<<"$axioms"; then echo "a theorem depends on sorry" >&2; exit 1; fi
  '';
  installPhase = "install -Dm755 .lake/build/bin/yen-cert-check $out/bin/yen-cert-check";
  meta = {
    description = "Lean 4 machine-checked verifier for Yen verdict certificates (`result.check.lean`)";
    mainProgram = "yen-cert-check";
  };
}
