class CreatePullRequests < ActiveRecord::Migration[8.0]
  def change
    create_table :pull_requests do |t|
      t.references :repository, null: false, foreign_key: true
      t.integer :number, null: false
      t.string :title
      t.string :state, null: false, default: "open"
      t.datetime :merged_at
      t.string :author_login
      t.string :html_url
      t.boolean :draft, null: false, default: false
      t.datetime :github_created_at
      t.datetime :github_updated_at

      t.timestamps
    end

    add_index :pull_requests, [ :repository_id, :number ], unique: true
    add_index :pull_requests, [ :repository_id, :state ]
  end
end
