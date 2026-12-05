class CreateHealthAssessments < ActiveRecord::Migration[8.0]
  def change
    create_table :health_assessments do |t|
      t.references :repository, null: false, foreign_key: true
      t.references :snapshot, null: true, index: false, foreign_key: { to_table: :repository_snapshots, on_delete: :nullify }
      t.integer :overall_score
      t.string :grade
      t.string :status
      t.string :confidence
      t.integer :coverage
      t.jsonb :categories, null: false, default: []
      t.string :methodology_version, null: false
      t.boolean :verified, null: false, default: false
      t.datetime :computed_at, null: false

      t.timestamps
    end

    add_index :health_assessments, :snapshot_id, unique: true, where: "snapshot_id IS NOT NULL"
    add_index :health_assessments, [ :repository_id, :computed_at ]
  end
end
