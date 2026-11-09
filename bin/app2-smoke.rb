NOTHING = Object.new
def probe(name, expected = NOTHING)
  r = yield
  if expected.equal?(NOTHING) || r == expected
    puts "ok   #{name}: #{r.inspect[0, 120]}"
  else
    puts "FAIL #{name}: got #{r.inspect[0, 300]}, expected #{expected.inspect[0, 300]}"
  end
rescue Exception => e
  puts "FAIL #{name}: #{e.class}: #{e.message[0, 300]}"
  bt = e.backtrace
  if bt
    i = 0
    while i < 10 && i < bt.size
      puts "       #{bt[i]}"
      i += 1
    end
  end
end

ROOT = File.join(ENV["TMPDIR"] || "/tmp", "por-app2")
def write(path, body)
  full = File.join(ROOT, path)
  acc = ""
  File.dirname(full).split("/").each { |p| next if p.empty?; acc += "/" + p; Dir.mkdir(acc) unless File.directory?(acc) }
  File.open(full, "w") { |f| f.write(body) }
end
write("app/models/application_record.rb", "class ApplicationRecord < ActiveRecord::Base\n  primary_abstract_class\nend\n")
write("app/models/post.rb", "class Post < ApplicationRecord\n  validates :title, presence: true\n  scope :titled, -> { order(:title) }\nend\n")
write("app/controllers/application_controller.rb", "class ApplicationController < ActionController::Base\nend\n")
write("app/controllers/posts_controller.rb", <<~R)
  class PostsController < ApplicationController
    def index
      @posts = Post.titled
    end

    def create
      @post = Post.new(title: params[:title])
      if @post.save
        redirect_to posts_path
      else
        render plain: @post.errors.full_messages.join(", "), status: :unprocessable_entity
      end
    end
  end
R
write("app/views/layouts/application.html.erb", "<html><body><%= yield %></body></html>")
write("app/views/posts/index.html.erb", "<h1><%= pluralize(@posts.size, \"post\") %></h1><ul><% @posts.each do |post| %><li><%= post.title %></li><% end %></ul>")

ENV["DATABASE_URL"] = "sqlite3::memory:"
probe("require rails/all parts") do
  require "rails"
  require "active_record/railtie"
  require "action_controller/railtie"
  require "action_view/railtie"
  true
end
probe("define and initialize the application") do
  class Blog < Rails::Application
    config.root = ROOT
    config.eager_load = false
    config.secret_key_base = "b" * 64
    config.logger = Logger.new(nil)
    config.hosts.clear
    config.active_record.maintain_test_schema = false if config.active_record.respond_to?(:maintain_test_schema=)
  end
  Blog.initialize!
  Blog.routes.draw { resources :posts, only: [:index, :create] }
  Rails.application.class
end
probe("schema") do
  ActiveRecord::Schema.verbose = false
  ActiveRecord::Schema.define { create_table(:posts) { |t| t.string :title; t.timestamps } }
  ActiveRecord::Base.lease_connection.tables
end
probe("Zeitwerk autoloads the model", "Post") { Post.name }
probe("model validation", [false, ["Title can't be blank"]]) { p = Post.new; [p.valid?, p.errors.full_messages] }
def app_request(method, path, params = {})
  r = Rack::MockRequest.new(Rails.application).request(method, path, params: params)
  [r.status, r.headers["location"] || r.body]
end
probe("POST /posts", [302, "http://example.org/posts"]) { app_request("POST", "/posts", title: "b") }
probe("POST /posts again", [302, "http://example.org/posts"]) { app_request("POST", "/posts", title: "a") }
probe("POST /posts invalid", [422, "Title can't be blank"]) { app_request("POST", "/posts", title: "") }
probe("GET /posts renders app/views in the layout", [200, "<html><body><h1>2 posts</h1><ul><li>a</li><li>b</li></ul></body></html>"]) { app_request("GET", "/posts") }
probe("the connection pool's reaper thread runs", [true, 20.0, "sleep"]) do
  reaper = Thread.list.find { |t| t.name == "AR Pool Reaper" }
  [!reaper.nil?, ActiveRecord::Base.connection_pool.reaper.frequency, reaper&.status]
end
probe("cleanup", false) do
  Dir.glob(File.join(ROOT, "**", "*")).sort.reverse.each { |f| File.directory?(f) ? Dir.rmdir(f) : File.delete(f) }
  Dir.rmdir(ROOT)
  File.exist?(ROOT)
end
