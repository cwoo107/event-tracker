# The stretch of dates a report covers, read from URL params:
#
#   range=fy       Jan 1 through the reference date (default)
#   range=quarter  start of the current quarter through the reference date
#   range=last30   the 30 days up to and including the reference date
#   range=month    one calendar month, month=YYYY-MM (the current month
#                  runs through the reference date)
#   range=custom   from=YYYY-MM-DD to=YYYY-MM-DD, taken literally
#
# Presets never run past the reference date, so a report answers "what
# has happened so far"; a custom range can reach into the future to
# include what's scheduled. Anything unparseable falls back to a sensible
# default instead of raising, since it all comes from a URL.
class ReportingPeriod
  PRESETS = %w[fy quarter last30 month custom].freeze
  MONTHS_OFFERED = 24

  attr_reader :preset, :starts_on, :ends_on, :reference_date

  def initialize(params = {}, reference_date: Date.current)
    params = params.respond_to?(:to_unsafe_h) ? params.to_unsafe_h : params.to_h.with_indifferent_access
    @reference_date = reference_date.to_date
    @preset = PRESETS.include?(params[:range].to_s) ? params[:range].to_s : "fy"
    @starts_on, @ends_on = bounds_for(params)
  end

  # Whole days, in the app's time zone, for a starts_at query.
  def time_range
    starts_on.beginning_of_day..ends_on.end_of_day
  end

  def label
    case preset
    when "fy" then "FY #{starts_on.year}"
    when "quarter" then "Q#{quarter_of(starts_on)} #{starts_on.year}"
    when "last30" then "Last 30 days"
    when "month" then starts_on.strftime("%B %Y")
    else "Custom range"
    end
  end

  # "Jan 1 – Dec 11, 2026", or with both years when they differ.
  def date_range_label
    if starts_on.year == ends_on.year
      "#{starts_on.strftime('%b %-d')} – #{ends_on.strftime('%b %-d, %Y')}"
    else
      "#{starts_on.strftime('%b %-d, %Y')} – #{ends_on.strftime('%b %-d, %Y')}"
    end
  end

  def month_key
    starts_on.strftime("%Y-%m")
  end

  # The newest month first, back MONTHS_OFFERED months, as [label, key].
  def month_options
    Array.new(MONTHS_OFFERED) do |i|
      month = reference_date.beginning_of_month << i
      [ month.strftime("%B %Y"), month.strftime("%Y-%m") ]
    end
  end

  def to_params
    case preset
    when "month" then { range: preset, month: month_key }
    when "custom" then { range: preset, from: starts_on.iso8601, to: ends_on.iso8601 }
    else { range: preset }
    end
  end

  private

  def bounds_for(params)
    case preset
    when "quarter" then [ quarter_start, reference_date ]
    when "last30" then [ reference_date - 29.days, reference_date ]
    when "month" then month_bounds(params[:month])
    when "custom" then custom_bounds(params[:from], params[:to])
    else [ reference_date.beginning_of_year, reference_date ]
    end
  end

  def quarter_start
    Date.new(reference_date.year, ((quarter_of(reference_date) - 1) * 3) + 1, 1)
  end

  def quarter_of(date)
    ((date.month - 1) / 3) + 1
  end

  def month_bounds(value)
    month = parse_date("#{value}-01") || reference_date.beginning_of_month
    month = reference_date.beginning_of_month if month > reference_date
    [ month, [ month.end_of_month, reference_date ].min ]
  end

  # Missing ends default to the start of the year / the reference date;
  # a reversed range is flipped rather than coming back empty.
  def custom_bounds(from, to)
    starts_on = parse_date(from) || reference_date.beginning_of_year
    ends_on = parse_date(to) || reference_date
    [ starts_on, ends_on ].minmax
  end

  def parse_date(value)
    return unless value.is_a?(String) && value.match?(/\A\d{4}-\d{2}-\d{2}\z/)

    Date.iso8601(value)
  rescue Date::Error
    nil
  end
end
