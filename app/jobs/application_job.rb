class ApplicationJob < ActiveJob::Base
  # Most retry behaviour is explicit in the jobs that talk to GitHub, because
  # the correct wait depends on rate-limit reset headers.
  discard_on ActiveJob::DeserializationError
end
