class CreateRepositorySnapshots < ActiveRecord::Migration[8.0]
  def change
    create_table :repository_snapshots do |t|
      t.references :repository, null: false, foreign_key: true
      t.datetime :captured_at, null: false
      t.string :commit_sha
      t.jsonb :payload, null: false, default: {}
      t.jsonb :availability, null: false, default: {}
      t.string :source, null: false, default: "github_api"

      t.timestamps
    end

    add_index :repository_snapshots, [ :repository_id, :captured_at ]
    add_index :repository_snapshots, :captured_at
  end
end
