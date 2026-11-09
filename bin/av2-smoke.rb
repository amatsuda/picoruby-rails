require "action_controller"
require "action_view"
require "tmpdir"
NOTHING = Object.new
def probe(name, expected = NOTHING)
  r = yield
  if expected.equal?(NOTHING) || r == expected
    puts "ok   #{name}: #{r.inspect[0, 100]}"
  else
    puts "FAIL #{name}: got #{r.inspect[0, 200]}, expected #{expected.inspect[0, 200]}"
  end
rescue Exception => e
  puts "FAIL #{name}: #{e.class}: #{e.message[0, 200]}"
  bt = e.backtrace
  if bt
    i = 0
    while i < 8 && i < bt.size
      puts "       #{bt[i]}"
      i += 1
    end
  end
end

DIR = File.join(ENV["TMPDIR"] || "/tmp", "por-views-#{$$}")
def write(path, body)
  full = File.join(DIR, path)
  dir = File.dirname(full)
  parts = dir.split("/")
  acc = ""
  parts.each { |p| next if p.empty?; acc += "/" + p; Dir.mkdir(acc) unless File.directory?(acc) }
  File.open(full, "w") { |f| f.write(body) }
end
write("layouts/application.html.erb", "<title><%= yield :title %></title><body><%= yield %></body>")
write("items/index.html.erb", "<% content_for :title, \"Items\" %><ul><%= render @items %></ul>")
write("items/_item.html.erb", "<li><%= item.name %> (<%= item_counter %>)</li>")
write("items/new.html.erb", "<%= form_with url: \"/items\", scope: :item do |f| %><%= f.text_field :name %><%= f.submit \"Save\" %><% end %>")

Item = Struct.new(:name) do
  def to_partial_path = "items/item"
end

class ItemsController < ActionController::Base
  self.view_paths = [DIR]
  layout "application"
  def index
    @items = [Item.new("a"), Item.new("b")]
  end
  def new; end
end
ROUTES = ActionDispatch::Routing::RouteSet.new
ROUTES.draw { get "/items" => "items#index"; get "/items/new" => "items#new" }
ItemsController.include ROUTES.url_helpers

def get(path)
  status, _h, body = ROUTES.call(Rack::MockRequest.env_for(path))
  out = +""
  body.each { |s| out << s }
  [status, out]
end

probe("file system templates, layout, content_for, collection with counter",
      [200, "<title>Items</title><body><ul><li>a (0)</li><li>b (1)</li></ul></body>"]) { get("/items") }
probe("form_with", [200, "<title></title><body><form action=\"/items\" accept-charset=\"UTF-8\" data-remote=\"true\" method=\"post\"><input type=\"hidden\" name=\"utf8\" value=\"&#x2713;\" autocomplete=\"off\" /><input type=\"text\" name=\"item[name]\" /><input type=\"submit\" name=\"commit\" value=\"Save\" data-disable-with=\"Save\" /></form></body>"]) { get("/items/new") }
VIEW = ActionView::Base.with_empty_template_cache.with_view_paths([DIR], {})
probe("simple_format", "<p>a\n<br />b</p>\n\n<p>c</p>") { VIEW.simple_format("a\nb\n\nc") }
probe("button_to", true) { VIEW.button_to("Go", "/go").start_with?(%(<form class="button_to" action="/go" accept-charset="UTF-8" method="post">)) }
probe("escape in attribute", %(<a href="/?a=1&amp;b=2">x</a>)) { VIEW.link_to("x", "/?a=1&b=2") }
probe("safe_join", "&lt;a&gt;<br>b") { VIEW.safe_join(["<a>", "b"], "<br>".html_safe) }
probe("cleanup", 0) do
  files = Dir.glob(File.join(DIR, "**", "*")).sort.reverse
  files.each { |f| File.directory?(f) ? Dir.rmdir(f) : File.delete(f) }
  Dir.rmdir(DIR)
  File.exist?(DIR) ? 1 : 0
end
