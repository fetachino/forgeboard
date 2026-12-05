class AddGithubIdentityToUsers < ActiveRecord::Migration[8.0]
  def change
    add_column :users, :name, :string, null: false, default: ""
    add_column :users, :github_uid, :bigint
    add_column :users, :github_login, :string
    add_column :users, :github_token, :text
    add_column :users, :github_connected_at, :datetime

    add_index :users, :github_uid, unique: true, where: "github_uid IS NOT NULL"
    add_index :users, :github_login
  end
end
