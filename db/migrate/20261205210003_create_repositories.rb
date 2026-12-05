class CreateRepositories < ActiveRecord::Migration[8.0]
  def change
    create_table :repositories do |t|
      t.references :workspace, null: false, foreign_key: true
      t.references :added_by, foreign_key: { to_table: :users }

      t.bigint :github_id
      t.string :full_name, null: false
      t.string :name, null: false
      t.string :owner_login, null: false
      t.text :description
      t.string :default_branch
      t.boolean :private, null: false, default: false
      t.boolean :archived, null: false, default: false
      t.boolean :fork, null: false, default: false
      t.string :html_url
      t.string :homepage
      t.string :language
      t.string :license_key
      t.string :license_name
      t.string :topics, array: true, default: []
      t.integer :stargazers_count, null: false, default: 0
      t.integer :forks_count, null: false, default: 0
      t.integer :watchers_count, null: false, default: 0
      t.integer :open_issues_count, null: false, default: 0
      t.integer :size_kb
      t.datetime :pushed_at
      t.datetime :github_created_at

      t.string :sync_status, null: false, default: "idle"
      t.text :sync_error
      t.datetime :sync_started_at
      t.datetime :synced_at

      t.string :analysis_status, null: false, default: "idle"
      t.text :analysis_error
      t.datetime :last_analyzed_at

      t.text :webhook_secret
      t.jsonb :settings, null: false, default: {}

      t.timestamps
    end

    add_index :repositories, [ :workspace_id, :full_name ], unique: true
    add_index :repositories, [ :workspace_id, :github_id ], unique: true, where: "github_id IS NOT NULL"
    add_index :repositories, :full_name
    add_index :repositories, :sync_status
  end
end
