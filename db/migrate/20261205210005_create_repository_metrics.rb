class CreateRepositoryMetrics < ActiveRecord::Migration[8.0]
  def change
    create_table :repository_metrics do |t|
      t.references :repository, null: false, foreign_key: true
      t.references :snapshot, null: true, foreign_key: { to_table: :repository_snapshots, on_delete: :cascade }
      t.string :name, null: false
      t.decimal :value, precision: 14, scale: 2
      t.string :unit
      t.string :source, null: false, default: "github"
      t.datetime :observed_at, null: false
      t.jsonb :metadata, null: false, default: {}

      t.timestamps
    end

    add_index :repository_metrics, [ :snapshot_id, :name ], unique: true, where: "snapshot_id IS NOT NULL"
    add_index :repository_metrics, [ :repository_id, :name, :observed_at ]
  end
end
