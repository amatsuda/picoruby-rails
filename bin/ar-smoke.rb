require "active_record"
NOTHING = Object.new
def probe(name, expected = NOTHING)
  r = yield
  if expected.equal?(NOTHING) || r == expected
    puts "ok   #{name}: #{r.inspect[0, 80]}"
  else
    puts "FAIL #{name}: got #{r.inspect[0, 80]}, expected #{expected.inspect[0, 80]}"
  end
rescue Exception => e
  puts "FAIL #{name}: #{e.class}: #{e.message[0, 200]}"
  bt = e.backtrace
  if bt
    i = 0
    while i < 6 && i < bt.size
      puts "       #{bt[i]}"
      i += 1
    end
  end
end
probe("ActiveRecord::VERSION") { ActiveRecord::VERSION::STRING }
probe("ActiveRecord::Base") { ActiveRecord::Base }
probe("Base.logger=") { ActiveRecord::Base.logger = Logger.new(nil); true }
probe("configurations") { ActiveRecord::Base.configurations.class }
probe("define model") { class Post < ActiveRecord::Base; end; Post.name }
probe("table_name") { Post.table_name }
probe("Relation") { ActiveRecord::Relation }
probe("Migration") { ActiveRecord::Migration }
probe("Schema") { ActiveRecord::Schema }
probe("ConnectionAdapters::AbstractAdapter") { ActiveRecord::ConnectionAdapters::AbstractAdapter }
probe("Type::Integer") { ActiveRecord::Type::Integer.new.cast("12") }
probe("Type::DateTime") { ActiveRecord::Type::DateTime.new.cast("2026-11-05 12:00:00") }
probe("establish_connection (sqlite3 :memory:)") { ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:", reaping_frequency: nil); true }
probe("connection") { ActiveRecord::Base.lease_connection.class }
probe("select_value", 2) { ActiveRecord::Base.lease_connection.select_value("SELECT 1 + 1") }
probe("Schema.define") do
  ActiveRecord::Schema.define do
    create_table :posts do |t|
      t.string :title
      t.integer :views, default: 0
      t.timestamps
    end
  end
  true
end
probe("columns", ["id", "title", "views", "created_at", "updated_at"]) { Post.column_names }
probe("create", 1) { Post.create!(title: "hello", views: 3).id }
probe("count", 1) { Post.count }
probe("find", "hello") { Post.find(1).title }
probe("where", ["hello"]) { Post.where(views: 3).pluck(:title) }
probe("update", "bye") { Post.first.update!(title: "bye"); Post.first.title }
probe("created_at", Time) { Post.first.created_at.class }
probe("order/limit", ["z"]) { Post.create!(title: "z"); Post.order(title: :desc).limit(1).pluck(:title) }
probe("destroy", 1) { Post.find(1).destroy; Post.count }
probe("transaction rollback", 1) do
  Post.transaction { Post.create!(title: "x"); raise ActiveRecord::Rollback }
  Post.count
end
