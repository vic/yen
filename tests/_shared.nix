# Shared helpers for Yen engine & core test suites.
self:
let
  b = builtins;
  yen = self.api;
  eq = expr: expected: { inherit expr expected; };
  yes = x: eq x true;
  no = x: eq x false;
  msgs = r: map (e: e.error) r.errors;
  codes = r: map (e: e.code) r.errors;
  hasCode = r: c: b.elem c (codes r);
  firstCode = xs: if xs == [ ] then null else (b.head xs).code;
in
{
  inherit
    self
    yen
    eq
    yes
    no
    msgs
    codes
    hasCode
    firstCode
    ;
}
