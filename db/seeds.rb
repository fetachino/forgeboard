# Idempotent development seed data.
return if Rails.env.test?

#
# The demo account is for local evaluation only. Set
# FORGEBOARD_SEED_REPOSITORIES=true to add three real public repositories and
# enqueue their first GitHub sync. No scores are invented: they only appear
# after the sync and analysis jobs complete.

demo = User.find_or_initialize_by(email_address: "ada@example.com")
if demo.new_record?
  demo.name = "Ada Lovelace"
  demo.password = "forgeboard-demo-123"
  demo.password_confirmation = "forgeboard-demo-123"
  demo.save!
end

workspace = demo.personal_workspace || demo.create_personal_workspace!
puts "Demo user: #{demo.email_address} / forgeboard-demo-123"
puts "Workspace: #{workspace.slug}"

if ENV["FORGEBOARD_SEED_REPOSITORIES"] == "true"
  %w[rails/solid_queue hotwired/turbo-rails github/choosealicense.com].each do |full_name|
    repository = workspace.repositories.find_or_create_by!(full_name: full_name) do |record|
      record.name = full_name.split("/").last
      record.owner_login = full_name.split("/").first
      record.html_url = "https://github.com/#{full_name}"
      record.added_by = demo
      record.sync_status = "queued"
    end

    SyncRepositoryJob.perform_later(repository.id, trigger: "seed") if repository.sync_queued?
  end
  puts "Queued #{workspace.repositories.count} repository sync(s)."
end
