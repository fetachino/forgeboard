class CreateVerificationRuns < ActiveRecord::Migration[8.0]
  def change
    create_table :verification_runs do |t|
      t.references :repository, null: false, foreign_key: true
      t.references :initiated_by, foreign_key: { to_table: :users }
      t.string :mode, null: false, default: "inspection"
      t.string :status, null: false, default: "queued"
      t.string :outcome
      t.string :commit_sha
      t.text :build_command
      t.text :test_command
      t.text :summary
      t.text :logs
      t.integer :checks_passed, null: false, default: 0
      t.integer :checks_failed, null: false, default: 0
      t.integer :checks_unavailable, null: false, default: 0
      t.datetime :started_at
      t.datetime :finished_at
      t.integer :duration_ms
      t.text :error_message
      t.jsonb :configuration, null: false, default: {}

      t.timestamps
    end

    add_index :verification_runs, [ :repository_id, :created_at ]
    add_index :verification_runs, :status
  end
end
