class CreateRepositoryCommits < ActiveRecord::Migration[8.0]
  def change
    create_table :repository_commits do |t|
      t.references :repository, null: false, foreign_key: true
      t.string :sha, null: false
      t.text :message
      t.string :author_name
      t.string :author_login
      t.datetime :committed_at, null: false
      t.string :html_url

      t.timestamps
    end

    add_index :repository_commits, [ :repository_id, :sha ], unique: true
    add_index :repository_commits, [ :repository_id, :committed_at ]
  end
end
