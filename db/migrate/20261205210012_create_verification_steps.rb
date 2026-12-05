class CreateVerificationSteps < ActiveRecord::Migration[8.0]
  def change
    create_table :verification_steps do |t|
      t.references :verification_run, null: false, foreign_key: true
      t.string :name, null: false
      t.string :kind, null: false, default: "inspection"
      t.string :status, null: false, default: "skipped"
      t.integer :position, null: false, default: 0
      t.text :command
      t.integer :exit_status
      t.integer :duration_ms
      t.text :output
      t.jsonb :details, null: false, default: {}
      t.datetime :started_at
      t.datetime :finished_at

      t.timestamps
    end

    add_index :verification_steps, [ :verification_run_id, :position ]
  end
end
