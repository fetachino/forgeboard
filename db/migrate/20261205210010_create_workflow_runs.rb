class CreateWorkflowRuns < ActiveRecord::Migration[8.0]
  def change
    create_table :workflow_runs do |t|
      t.references :repository, null: false, foreign_key: true
      t.bigint :github_run_id, null: false
      t.string :name
      t.string :workflow_name
      t.string :status
      t.string :conclusion
      t.string :branch
      t.string :event
      t.datetime :run_started_at
      t.string :html_url

      t.timestamps
    end

    add_index :workflow_runs, [ :repository_id, :github_run_id ], unique: true
    add_index :workflow_runs, [ :repository_id, :run_started_at ]
  end
end
