require "action_controller"
require "action_view"
require "action_view/testing/resolvers"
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
    while i < 8 && i < bt.size
      puts "       #{bt[i]}"
      i += 1
    end
  end
end

TEMPLATES = {
  "posts/index.html.erb" => "<h1><%= @title %></h1>\n<%= render partial: \"posts/post\", collection: @posts %>",
  "posts/_post.html.erb" => "<li><%= post %></li>\n",
  "posts/show.html.erb" => "<p><%= name %>: <%= link_to name, \"/posts/1\" %></p>",
  "layouts/application.html.erb" => "<html><%= yield %></html>",
  "pages/hello.html.erb" => "Hello, <%= @who %>!",
}

probe("ActionView::VERSION") { ActionView::VERSION::STRING }
probe("ERB handler", "x=3") do
  t = ActionView::Template.new("x=<%= 1 + 2 %>", "inline", ActionView::Template::Handlers::ERB.new, locals: [], format: :html)
  t.render(ActionView::Base.with_empty_template_cache.empty, {})
end
probe("FixtureResolver") do
  RESOLVER = ActionView::FixtureResolver.new(TEMPLATES)
  RESOLVER.class
end
probe("ActionView::Base.with_view_paths") do
  VIEW = ActionView::Base.with_empty_template_cache.with_view_paths([RESOLVER], {})
  VIEW.class.superclass
end
probe("render inline", "1 &lt; 2") { VIEW.render(inline: "<%= '1 < 2' %>") }
probe("render inline with locals", "hi bob") { VIEW.render(inline: "hi <%= name %>", locals: { name: "bob" }) }
probe("render template + partial collection", "<h1>T</h1>\n<li>a</li>\n<li>b</li>\n") do
  VIEW.assign(title: "T", posts: ["a", "b"])
  VIEW.render(template: "posts/index")
end
probe("render template with locals + link_to", %(<p>x: <a href="/posts/1">x</a></p>)) { VIEW.render(template: "posts/show", locals: { name: "x" }) }
probe("content_tag", %(<div class="c">&lt;b&gt;</div>)) { VIEW.content_tag(:div, "<b>", class: "c") }
probe("tag.span", %(<span id="i">t</span>)) { VIEW.tag.span("t", id: "i") }
probe("number_with_delimiter", "1,234,567") { VIEW.number_with_delimiter(1234567) }
probe("pluralize", "2 posts") { VIEW.pluralize(2, "post") }
probe("truncate", "Hello w...") { VIEW.truncate("Hello world!", length: 10) }
probe("html_safe concat", "<b>&lt;i&gt;") { ("<b>".html_safe + "<i>").to_s }

class PagesController < ActionController::Base
  self.view_paths = [RESOLVER]
  layout "application"
  def hello
    @who = "world"
  end
end
ROUTES = ActionDispatch::Routing::RouteSet.new
ROUTES.draw { get "/hello" => "pages#hello" }
probe("controller renders template in layout", [200, "<html>Hello, world!</html>"]) do
  status, _headers, body = ROUTES.call(Rack::MockRequest.env_for("/hello"))
  out = +""
  body.each { |s| out << s }
  [status, out]
end
