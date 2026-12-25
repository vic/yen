# Memoized fixed-point combinator: ties `x = f x` to one shared thunk per call.
_: f:
let
  x = f x;
in
x
