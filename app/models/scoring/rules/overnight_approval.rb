module Scoring
  module Rules
    # "Block same-day round trips over 3 hours each way - require an
    # approved overnight." Liaison-invariant (same drive from the office
    # for everyone) but still evaluated per-candidate so it surfaces
    # consistently in the explanation panel regardless of who's picked.
    # "Each way" is the longest single leg, so a chained event far from HQ
    # is caught whether its long leg is the drive out or the drive home.
    class OvernightApproval
      def initialize(event, _liaison, threshold_hours:)
        @event = event
        @threshold_hours = threshold_hours
      end

      def violation
        return nil if @threshold_hours.blank?
        return nil if @event.overnight_approved?
        return nil if (@event.longest_leg_drive_minutes || 0) <= @threshold_hours.to_f * 60

        "one-way drive (#{@event.longest_leg_drive_minutes} min) exceeds the #{@threshold_hours.to_f}h " \
          "same-day threshold without an approved overnight"
      end
    end
  end
end
