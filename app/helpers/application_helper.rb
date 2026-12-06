module ApplicationHelper
  def score_tone(score)
    return "neutral" if score.nil?
    return "positive" if score >= 85
    return "good" if score >= 70
    return "warning" if score >= 55

    "danger"
  end

  def score_label(score)
    return "Not scored" if score.nil?
    return "Healthy" if score >= 85
    return "Solid" if score >= 70
    return "Needs attention" if score >= 55

    "At risk"
  end

  def status_tone(status)
    case status.to_s
    when "healthy", "verified", "completed", "passed", "processed", "positive", "success"
      "positive"
    when "solid", "good", "inspection_only", "reviewed"
      "good"
    when "needs_attention", "attention", "warning", "unavailable", "ignored", "queued", "partial"
      "warning"
    when "at_risk", "failed", "danger", "failure", "timed_out"
      "danger"
    else
      "neutral"
    end
  end

  def status_label(status)
    status.to_s.tr("_", " ").sub(/\A./) { |letter| letter.upcase }
  end

  def provenance_label(source)
    {
      "github" => "From GitHub",
      "forgeboard" => "Calculated by Forgeboard",
      "verification" => "Verification"
    }.fetch(source.to_s, source.to_s.humanize)
  end

  def provenance_tone(source)
    { "github" => "github", "forgeboard" => "calculated", "verification" => "verified" }
      .fetch(source.to_s, "neutral")
  end

  def evidence_tone(status)
    { "supports" => "positive", "concerns" => "danger", "unavailable" => "warning", "info" => "neutral" }
      .fetch(status.to_s, "neutral")
  end

  def category_status_tone(status)
    { "strong" => "positive", "fair" => "good", "weak" => "danger", "unavailable" => "neutral" }
      .fetch(status.to_s, "neutral")
  end

  def score_ring_style(score)
    value = score.to_i.clamp(0, 100)
    color = case score_tone(score)
    when "positive" then "#3ddc97"
    when "good" then "#66aaff"
    when "warning" then "#f0b95b"
    when "danger" then "#ff7b7b"
    else "#5f7184"
    end
    "background: conic-gradient(#{color} #{value * 3.6}deg, rgba(255,255,255,0.07) 0deg);"
  end

  def format_timestamp(value)
    return "—" if value.blank?

    value.utc.strftime("%b %-d, %Y · %H:%M UTC")
  end

  def format_date(value)
    return "—" if value.blank?

    time = value.is_a?(Date) && !value.is_a?(DateTime) ? value.to_time : value
    time.utc.strftime("%b %-d, %Y")
  end

  def relative_time(value)
    return "unknown" if value.blank?

    seconds = (Time.current - value).to_i
    return "just now" if seconds.abs < 60
    return "#{seconds / 60} min ago" if seconds.abs < 3_600
    return "#{seconds / 3_600} hr ago" if seconds.abs < 86_400
    return "#{seconds / 86_400} days ago" if seconds.abs < 2_592_000

    format_date(value)
  end

  def duration_label(milliseconds)
    return "—" if milliseconds.nil?

    if milliseconds < 1_000
      "#{milliseconds} ms"
    else
      "#{format('%.1f', milliseconds / 1000.0)} s"
    end
  end

  def human_bytes(bytes)
    return "—" if bytes.nil?

    if bytes >= 1_048_576
      "#{format('%.1f', bytes / 1_048_576.0)} MB"
    elsif bytes >= 1_024
      "#{format('%.1f', bytes / 1_024.0)} KB"
    else
      "#{bytes} B"
    end
  end

  def short_category_label(label)
    {
      "Maintenance activity" => "Maintenance",
      "CI reliability" => "CI",
      "Release consistency" => "Releases",
      "Documentation" => "Docs",
      "Test and build evidence" => "Tests",
      "Dependency maintenance" => "Dependencies",
      "Reproducibility" => "Reproducibility"
    }.fetch(label.to_s, label)
  end

  def category_icon(key)
    {
      "maintenance" => "◷",
      "ci" => "▣",
      "releases" => "◈",
      "documentation" => "▤",
      "testing" => "◍",
      "dependencies" => "⛓",
      "reproducibility" => "⧉"
    }.fetch(key.to_s, "•")
  end

  def nav_active?(controller, *actions)
    controller_name == controller && (actions.empty? || actions.include?(action_name))
  end

  def nav_link_class(active)
    active ? "nav-link nav-link-active" : "nav-link"
  end

  def user_initials(name)
    name.to_s.split(/\s+/).first(2).map { |part| part.first }.join.upcase.presence || "?"
  end

  def score_summary(assessment)
    return "Not analyzed yet" if assessment.nil?

    "#{assessment.overall_score}/100 · #{assessment.grade} · #{assessment.confidence.humanize} confidence"
  end

  def verification_outcome_label(outcome)
    {
      "verified" => "Verified by execution",
      "inspection_only" => "Inspection only",
      "failed" => "Verification failed",
      "unavailable" => "Execution unavailable"
    }.fetch(outcome.to_s, "Not finished")
  end
end
