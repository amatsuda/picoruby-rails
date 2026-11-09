# TOPLEVEL_BINDING: a binding of a top-level scope, self main and no local
# variables, as ERB#result's default and `rails runner` use it. PicoRuby
# has Binding but not the constant; this file's own top level stands in
# for the main script's. Candidate for PicoRuby.
TOPLEVEL_BINDING = binding
