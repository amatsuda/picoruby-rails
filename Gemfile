# What bin/por puts on PicoRuby's load path when it runs outside an app with
# a bundle of its own: Rails from the checkout, whose gemspecs bring the
# rest, and propshaft, which generated apps and examples/blog need.
source "https://rubygems.org"

gem "rails", path: ENV.fetch("RAILS", "/Users/a_matsuda/src/github.com/rails/rails")
gem "propshaft"
# the server of `rails server` on PicoRuby (lib/rackup/handler/picoruby.rb)
gem "webrick"
