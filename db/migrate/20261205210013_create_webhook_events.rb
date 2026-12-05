class CreateWebhookEvents < ActiveRecord::Migration[8.0]
  def change
    create_table :webhook_events do |t|
      t.references :repository, null: true, foreign_key: true
      t.string :delivery_id, null: false
      t.string :event, null: false
      t.string :action
      t.jsonb :payload, null: false, default: {}
      t.boolean :signature_valid, null: false, default: false
      t.string :status, null: false, default: "pending"
      t.text :error_message
      t.datetime :received_at, null: false
      t.datetime :processed_at

      t.timestamps
    end

    add_index :webhook_events, :delivery_id, unique: true
    add_index :webhook_events, [ :repository_id, :event ]
    add_index :webhook_events, :status
  end
end
