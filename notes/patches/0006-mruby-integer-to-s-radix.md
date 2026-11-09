# mruby: Integer#to_s reads a non-Integer radix as garbage

Status: opened upstream 2026-11-05 (mruby/mruby#7743). Not shimmed (a genuine bug, only
reachable through a wrong call; CRuby raises TypeError).

`1.to_s("F")` → `ArgumentError: invalid radix 4305668208` (a pointer's bits). Found when
a BigDecimal shim returned an Integer where CRuby returns one too and the test called
`to_s("F")` on it.
