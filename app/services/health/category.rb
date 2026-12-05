module Health
  # Shared plumbing for the seven category calculators.
  class Category
    attr_reader :repository, :snapshot, :now

    def initialize(repository:, snapshot:, now: Time.current)
      @repository = repository
      @snapshot = snapshot
      @now = now
    end

    private

      def payload
        snapshot.payload
      end

      def counts
        payload.fetch("counts", {})
      end

      def metadata
        @metadata ||= Methodology.category(self.class::KEY)
      end

      def result(score:, summary:, evidence:, signals: {}, availability: "available", verified: false)
        clamped = score.nil? ? nil : [ [ score, 100 ].min, 0 ].max.round
        {
          "key" => self.class::KEY,
          "label" => metadata[:label],
          "weight" => metadata[:weight],
          "score" => clamped,
          "status" => Methodology.category_status(clamped),
          "summary" => summary,
          "availability" => availability,
          "verified" => verified,
          "evidence" => evidence,
          "signals" => signals,
          "observed_at" => (availability == "unavailable" ? snapshot.captured_at : now).utc.iso8601
        }
      end

      def evidence(label:, detail:, source: "github", status: "info", observed_at: nil)
        timestamp = observed_at || (source == "github" ? snapshot.captured_at : now)
        {
          "label" => label,
          "detail" => detail,
          "source" => source,
          "status" => status,
          "observed_at" => timestamp.utc.iso8601
        }
      end

      def unavailable_result(summary:, detail: nil, signals: {})
        result(
          score: nil,
          summary: summary,
          availability: "unavailable",
          signals: signals,
          evidence: [
            evidence(label: "Measurement", detail: detail || summary, source: "forgeboard", status: "unavailable")
          ]
        )
      end

      def parse_time(value)
        return nil if value.blank?
        return value.utc if value.is_a?(Time)

        Time.zone.parse(value.to_s)&.utc
      rescue ArgumentError
        nil
      end

      def days_since(time)
        return nil if time.nil?

        ((now - time) / 1.day).floor
      end

      def relative_time(time)
        days = days_since(time)
        return "unknown" if days.nil?
        return "today" if days <= 0
        return "1 day ago" if days == 1

        "#{days} days ago"
      end

      def formatted_date(time)
        time&.utc&.strftime("%b %-d, %Y")
      end

      def latest_execution
        @latest_execution ||= repository.verification_runs
          .where(status: "completed")
          .order(finished_at: :desc)
          .limit(10)
          .to_a
          .find(&:executed?)
      end

      def verified_execution
        execution = latest_execution
        execution if execution&.outcome_verified?
      end
  end
end
