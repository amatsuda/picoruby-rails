# The bundle libexec/picoruby and bin/prails run with from this checkout (an app has
# its own): the gem itself (railties and webrick come with it), Rails from
# the checkout RAILS names or else from GitHub's main, whose gemspecs bring
# the rest, and propshaft, which generated apps need.
source "https://rubygems.org"

gemspec

if ENV["RAILS"]
  gem "rails", path: ENV["RAILS"]
else
  gem "rails", github: "rails/rails", branch: "main"
end
gem "propshaft"
