class CreateReleases < ActiveRecord::Migration[8.0]
  def change
    create_table :releases do |t|
      t.references :repository, null: false, foreign_key: true
      t.string :tag_name, null: false
      t.string :name
      t.datetime :published_at
      t.string :html_url
      t.boolean :prerelease, null: false, default: false
      t.boolean :draft, null: false, default: false

      t.timestamps
    end

    add_index :releases, [ :repository_id, :tag_name ], unique: true
    add_index :releases, [ :repository_id, :published_at ]
  end
end
