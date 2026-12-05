class CreateWorkspaces < ActiveRecord::Migration[8.0]
  def change
    create_table :workspaces do |t|
      t.references :owner, null: false, foreign_key: { to_table: :users }
      t.string :name, null: false
      t.string :slug, null: false

      t.timestamps
    end

    add_index :workspaces, :slug, unique: true
  end
end
