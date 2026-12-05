# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.0].define(version: 2026_12_05_210014) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "health_assessments", force: :cascade do |t|
    t.bigint "repository_id", null: false
    t.bigint "snapshot_id"
    t.integer "overall_score"
    t.string "grade"
    t.string "status"
    t.string "confidence"
    t.integer "coverage"
    t.jsonb "categories", default: [], null: false
    t.string "methodology_version", null: false
    t.boolean "verified", default: false, null: false
    t.datetime "computed_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["repository_id", "computed_at"], name: "index_health_assessments_on_repository_id_and_computed_at"
    t.index ["repository_id"], name: "index_health_assessments_on_repository_id"
    t.index ["snapshot_id"], name: "index_health_assessments_on_snapshot_id", unique: true, where: "(snapshot_id IS NOT NULL)"
  end

  create_table "memberships", force: :cascade do |t|
    t.bigint "workspace_id", null: false
    t.bigint "user_id", null: false
    t.string "role", default: "member", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id"], name: "index_memberships_on_user_id"
    t.index ["workspace_id", "user_id"], name: "index_memberships_on_workspace_id_and_user_id", unique: true
    t.index ["workspace_id"], name: "index_memberships_on_workspace_id"
  end

  create_table "pull_requests", force: :cascade do |t|
    t.bigint "repository_id", null: false
    t.integer "number", null: false
    t.string "title"
    t.string "state", default: "open", null: false
    t.datetime "merged_at"
    t.string "author_login"
    t.string "html_url"
    t.boolean "draft", default: false, null: false
    t.datetime "github_created_at"
    t.datetime "github_updated_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["repository_id", "number"], name: "index_pull_requests_on_repository_id_and_number", unique: true
    t.index ["repository_id", "state"], name: "index_pull_requests_on_repository_id_and_state"
    t.index ["repository_id"], name: "index_pull_requests_on_repository_id"
  end

  create_table "releases", force: :cascade do |t|
    t.bigint "repository_id", null: false
    t.string "tag_name", null: false
    t.string "name"
    t.datetime "published_at"
    t.string "html_url"
    t.boolean "prerelease", default: false, null: false
    t.boolean "draft", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["repository_id", "published_at"], name: "index_releases_on_repository_id_and_published_at"
    t.index ["repository_id", "tag_name"], name: "index_releases_on_repository_id_and_tag_name", unique: true
    t.index ["repository_id"], name: "index_releases_on_repository_id"
  end

  create_table "repositories", force: :cascade do |t|
    t.bigint "workspace_id", null: false
    t.bigint "added_by_id"
    t.bigint "github_id"
    t.string "full_name", null: false
    t.string "name", null: false
    t.string "owner_login", null: false
    t.text "description"
    t.string "default_branch"
    t.boolean "private", default: false, null: false
    t.boolean "archived", default: false, null: false
    t.boolean "fork", default: false, null: false
    t.string "html_url"
    t.string "homepage"
    t.string "language"
    t.string "license_key"
    t.string "license_name"
    t.string "topics", default: [], array: true
    t.integer "stargazers_count", default: 0, null: false
    t.integer "forks_count", default: 0, null: false
    t.integer "watchers_count", default: 0, null: false
    t.integer "open_issues_count", default: 0, null: false
    t.integer "size_kb"
    t.datetime "pushed_at"
    t.datetime "github_created_at"
    t.string "sync_status", default: "idle", null: false
    t.text "sync_error"
    t.datetime "sync_started_at"
    t.datetime "synced_at"
    t.string "analysis_status", default: "idle", null: false
    t.text "analysis_error"
    t.datetime "last_analyzed_at"
    t.text "webhook_secret"
    t.jsonb "settings", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["added_by_id"], name: "index_repositories_on_added_by_id"
    t.index ["full_name"], name: "index_repositories_on_full_name"
    t.index ["sync_status"], name: "index_repositories_on_sync_status"
    t.index ["workspace_id", "full_name"], name: "index_repositories_on_workspace_id_and_full_name", unique: true
    t.index ["workspace_id", "github_id"], name: "index_repositories_on_workspace_id_and_github_id", unique: true, where: "(github_id IS NOT NULL)"
    t.index ["workspace_id"], name: "index_repositories_on_workspace_id"
  end

  create_table "repository_commits", force: :cascade do |t|
    t.bigint "repository_id", null: false
    t.string "sha", null: false
    t.text "message"
    t.string "author_name"
    t.string "author_login"
    t.datetime "committed_at", null: false
    t.string "html_url"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["repository_id", "committed_at"], name: "index_repository_commits_on_repository_id_and_committed_at"
    t.index ["repository_id", "sha"], name: "index_repository_commits_on_repository_id_and_sha", unique: true
    t.index ["repository_id"], name: "index_repository_commits_on_repository_id"
  end

  create_table "repository_metrics", force: :cascade do |t|
    t.bigint "repository_id", null: false
    t.bigint "snapshot_id"
    t.string "name", null: false
    t.decimal "value", precision: 14, scale: 2
    t.string "unit"
    t.string "source", default: "github", null: false
    t.datetime "observed_at", null: false
    t.jsonb "metadata", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["repository_id", "name", "observed_at"], name: "idx_on_repository_id_name_observed_at_0cc9c9bf74"
    t.index ["repository_id"], name: "index_repository_metrics_on_repository_id"
    t.index ["snapshot_id", "name"], name: "index_repository_metrics_on_snapshot_id_and_name", unique: true, where: "(snapshot_id IS NOT NULL)"
    t.index ["snapshot_id"], name: "index_repository_metrics_on_snapshot_id"
  end

  create_table "repository_snapshots", force: :cascade do |t|
    t.bigint "repository_id", null: false
    t.datetime "captured_at", null: false
    t.string "commit_sha"
    t.jsonb "payload", default: {}, null: false
    t.jsonb "availability", default: {}, null: false
    t.string "source", default: "github_api", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["captured_at"], name: "index_repository_snapshots_on_captured_at"
    t.index ["repository_id", "captured_at"], name: "index_repository_snapshots_on_repository_id_and_captured_at"
    t.index ["repository_id"], name: "index_repository_snapshots_on_repository_id"
  end

  create_table "sessions", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "ip_address"
    t.string "user_agent"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id"], name: "index_sessions_on_user_id"
  end

  create_table "users", force: :cascade do |t|
    t.string "email_address", null: false
    t.string "password_digest", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "name", default: "", null: false
    t.bigint "github_uid"
    t.string "github_login"
    t.text "github_token"
    t.datetime "github_connected_at"
    t.index ["email_address"], name: "index_users_on_email_address", unique: true
    t.index ["github_login"], name: "index_users_on_github_login"
    t.index ["github_uid"], name: "index_users_on_github_uid", unique: true, where: "(github_uid IS NOT NULL)"
  end

  create_table "verification_runs", force: :cascade do |t|
    t.bigint "repository_id", null: false
    t.bigint "initiated_by_id"
    t.string "mode", default: "inspection", null: false
    t.string "status", default: "queued", null: false
    t.string "outcome"
    t.string "commit_sha"
    t.text "build_command"
    t.text "test_command"
    t.text "summary"
    t.text "logs"
    t.integer "checks_passed", default: 0, null: false
    t.integer "checks_failed", default: 0, null: false
    t.integer "checks_unavailable", default: 0, null: false
    t.datetime "started_at"
    t.datetime "finished_at"
    t.integer "duration_ms"
    t.text "error_message"
    t.jsonb "configuration", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["initiated_by_id"], name: "index_verification_runs_on_initiated_by_id"
    t.index ["repository_id", "created_at"], name: "index_verification_runs_on_repository_id_and_created_at"
    t.index ["repository_id"], name: "index_verification_runs_on_repository_id"
    t.index ["status"], name: "index_verification_runs_on_status"
  end

  create_table "verification_steps", force: :cascade do |t|
    t.bigint "verification_run_id", null: false
    t.string "name", null: false
    t.string "kind", default: "inspection", null: false
    t.string "status", default: "skipped", null: false
    t.integer "position", default: 0, null: false
    t.text "command"
    t.integer "exit_status"
    t.integer "duration_ms"
    t.text "output"
    t.jsonb "details", default: {}, null: false
    t.datetime "started_at"
    t.datetime "finished_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["verification_run_id", "position"], name: "index_verification_steps_on_verification_run_id_and_position"
    t.index ["verification_run_id"], name: "index_verification_steps_on_verification_run_id"
  end

  create_table "webhook_events", force: :cascade do |t|
    t.bigint "repository_id"
    t.string "delivery_id", null: false
    t.string "event", null: false
    t.string "action"
    t.jsonb "payload", default: {}, null: false
    t.boolean "signature_valid", default: false, null: false
    t.string "status", default: "pending", null: false
    t.text "error_message"
    t.datetime "received_at", null: false
    t.datetime "processed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["delivery_id"], name: "index_webhook_events_on_delivery_id", unique: true
    t.index ["repository_id", "event"], name: "index_webhook_events_on_repository_id_and_event"
    t.index ["repository_id"], name: "index_webhook_events_on_repository_id"
    t.index ["status"], name: "index_webhook_events_on_status"
  end

  create_table "workflow_runs", force: :cascade do |t|
    t.bigint "repository_id", null: false
    t.bigint "github_run_id", null: false
    t.string "name"
    t.string "workflow_name"
    t.string "status"
    t.string "conclusion"
    t.string "branch"
    t.string "event"
    t.datetime "run_started_at"
    t.string "html_url"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["repository_id", "github_run_id"], name: "index_workflow_runs_on_repository_id_and_github_run_id", unique: true
    t.index ["repository_id", "run_started_at"], name: "index_workflow_runs_on_repository_id_and_run_started_at"
    t.index ["repository_id"], name: "index_workflow_runs_on_repository_id"
  end

  create_table "workspaces", force: :cascade do |t|
    t.bigint "owner_id", null: false
    t.string "name", null: false
    t.string "slug", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["owner_id"], name: "index_workspaces_on_owner_id"
    t.index ["slug"], name: "index_workspaces_on_slug", unique: true
  end

  add_foreign_key "health_assessments", "repositories"
  add_foreign_key "health_assessments", "repository_snapshots", column: "snapshot_id", on_delete: :nullify
  add_foreign_key "memberships", "users"
  add_foreign_key "memberships", "workspaces"
  add_foreign_key "pull_requests", "repositories"
  add_foreign_key "releases", "repositories"
  add_foreign_key "repositories", "users", column: "added_by_id"
  add_foreign_key "repositories", "workspaces"
  add_foreign_key "repository_commits", "repositories"
  add_foreign_key "repository_metrics", "repositories"
  add_foreign_key "repository_metrics", "repository_snapshots", column: "snapshot_id", on_delete: :cascade
  add_foreign_key "repository_snapshots", "repositories"
  add_foreign_key "sessions", "users"
  add_foreign_key "verification_runs", "repositories"
  add_foreign_key "verification_runs", "users", column: "initiated_by_id"
  add_foreign_key "verification_steps", "verification_runs"
  add_foreign_key "webhook_events", "repositories"
  add_foreign_key "workflow_runs", "repositories"
  add_foreign_key "workspaces", "users", column: "owner_id"
end
