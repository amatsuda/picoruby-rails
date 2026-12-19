# The bundle bin/por and bin/prails run with from this checkout (an app has
# its own): the gem itself (railties and webrick come with it), Rails from
# the checkout, whose gemspecs bring the rest, and propshaft, which
# generated apps and examples/blog need.
source "https://rubygems.org"

gemspec

gem "rails", path: ENV.fetch("RAILS", "/Users/a_matsuda/src/github.com/rails/rails")
gem "propshaft"
