# Load the Rails application.
require_relative "application"

# Initialize the Rails application.
Rails.application.initialize!

# PicoRuby's host build opens only in-memory SQLite databases, so every boot
# starts empty: load the schema, as `bin/rails db:prepare` would. Here, after
# initialize!, since the end of boot disconnects the pool's idle connections
# and an in-memory database goes with its connection.
ActiveRecord::Schema.verbose = false
load File.expand_path("../db/schema.rb", __dir__)
