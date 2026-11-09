ActiveRecord::Schema.define do
  create_table :posts, if_not_exists: true do |t|
    t.string :title
    t.timestamps
  end
end
