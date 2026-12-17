# An EventLog as a board-report PDF: landscape Letter, set in Inter (the
# app's typeface, bundled in vendor/fonts/inter under the SIL OFL) in the
# app's palette. Page 1 is the title block and summary - headline
# figures, workload by host, events by type and region - and the log
# itself starts on page 2: one row per event with a repeating header,
# each event's notes in full underneath it, and a totals row.
#
#   EventLog::PdfDocument.new(log).render # => "%PDF-1.4..."
#
# Lives beside EventLog in app/models rather than an app/pdfs folder: it's
# a plain Ruby object about the log, like the rest of the domain.
#
# The *_rows methods return exactly the text that's printed, so it can be
# checked without parsing the PDF. Every string passes through #clean,
# which drops control characters and swaps anything Inter has no glyph
# for (CJK, emoji, ...) for "?" - it can never raise on odd input, and
# never prints empty boxes.
class EventLog::PdfDocument
  FONTS = Rails.root.join("vendor/fonts/inter")
  FONT = "Inter".freeze

  # Hex without the # (Prawn's format), named after the Tailwind tokens.
  COLORS = {
    brand_900: "0f2818", brand_700: "1f4d2b", slate_900: "0f172a", slate_700: "334155",
    slate_500: "64748b", slate_400: "94a3b8", slate_300: "cbd5e1", slate_200: "e2e8f0"
  }.freeze

  MARGIN = { top: 40, right: 36, bottom: 48, left: 36 }.freeze
  # Date, Event, Type, Location, Hosts, Status, Attendance, Miles, Drive, Overnight.
  LOG_COLUMN_WIDTHS = [ 84, 140, 68, 80, 108, 50, 50, 40, 52, 48 ].freeze
  LOG_HEADERS = %w[Date Event Type Location Hosts Status Attendance Miles Drive Overnight].freeze
  NUMERIC_LOG_COLUMNS = [ 6, 7, 8 ].freeze
  # Generous, but keeps one event's notes from outgrowing a whole page
  # (which a table row can't be split across).
  MAX_NOTE_LENGTH = 6_000
  EMPTY = "—".freeze

  def initialize(log)
    @log = log
  end

  def render
    pdf = Prawn::Document.new(page_size: "LETTER", page_layout: :landscape,
                              margin: MARGIN.values_at(:top, :right, :bottom, :left),
                              info: { Title: clean("#{account_name} event log, #{period_heading}"),
                                      Creator: "USAN Event Liaison Tracker" })
    pdf.font_families.update(FONT => { normal: FONTS.join("Inter-Regular.ttf").to_s,
                                       bold: FONTS.join("Inter-SemiBold.ttf").to_s })
    pdf.font(FONT, size: 8)
    pdf.default_leading = 1

    draw_title_block(pdf)
    draw_summary(pdf)
    draw_breakdowns(pdf)
    pdf.start_new_page
    draw_log(pdf)
    draw_footer(pdf)
    pdf.render
  end

  # --- What's printed -----------------------------------------------------

  def title_lines
    [
      account_name.upcase,
      "Event log",
      period_heading,
      clean(@log.filter_labels.values.join(" | ")),
      "Generated #{@log.generated_at.strftime('%b %-d, %Y, %H:%M')}"
    ]
  end

  def summary_figures
    totals = @log.totals
    [
      [ "Events hosted", delimited(totals.hosted) ],
      [ "Completed", delimited(totals.completed) ],
      [ "Attendance", delimited(totals.attendance) ],
      [ "Miles driven", delimited(totals.miles) ],
      [ "Drive hours", delimited(totals.drive_hours) ],
      [ "Weekend events", delimited(totals.weekend) ],
      [ "Overnight stays", delimited(totals.overnight) ]
    ]
  end

  # "Totals count hosted events ..." plus what's listed but not counted.
  def totals_note
    totals = @log.totals
    left_out = { "unassigned" => totals.unassigned, "cancelled" => totals.cancelled }
               .select { |_, count| count.positive? }
               .map { |status, count| "#{count} #{status}" }
    note = "Totals count hosted events (assigned or completed). Drive figures are round trips, " \
           "with chained events counted once."
    left_out.any? ? "#{note} Also listed but not totaled: #{left_out.to_sentence}." : note
  end

  def host_rows
    @log.host_rows.map do |row|
      [ clean(row.name), delimited(row.events), delimited(row.weekend), delimited(row.miles), delimited(row.drive_hours) ]
    end
  end

  def type_rows
    @log.counts_by_type.map { |name, count| [ clean(name), delimited(count) ] }
  end

  def region_rows
    @log.counts_by_region.map { |name, count| [ clean(name), delimited(count) ] }
  end

  # One entry per event: the row's cells, plus its notes (or nil).
  def log_rows
    @log.events.map do |event|
      {
        event: event,
        cells: [
          "#{event.starts_at.strftime('%a, %b %-d, %Y')}\n#{event.starts_at.strftime('%H:%M')}–#{event.ends_at.strftime('%H:%M')}",
          "#{clean(event.title)}\n#{event.reference_code}",
          clean(event.event_type.name),
          location(event),
          hosts(event),
          status_label(event.status),
          event.estimated_attendees ? delimited(event.estimated_attendees) : EMPTY,
          event.total_drive_distance_miles ? delimited(event.total_drive_distance_miles.round) : EMPTY,
          drive_time(event.total_drive_time_minutes) || EMPTY,
          overnight(event)
        ],
        notes: notes(event)
      }
    end
  end

  def totals_cells
    totals = @log.totals
    [ "Totals | #{pluralize(totals.hosted, 'hosted event')}", delimited(totals.attendance), delimited(totals.miles),
      drive_time(totals.drive_minutes), delimited(totals.overnight) ]
  end

  # Printable text: NFC, no control characters but newlines, and "?" for
  # any character (grapheme, so an emoji sequence is one "?") Inter can't draw.
  def clean(text)
    text.to_s.unicode_normalize(:nfc)
        .gsub(/\r\n?/, "\n").tr("\t", " ").gsub(/[^\P{Cc}\n]/, "")
        .each_grapheme_cluster.map { |cluster| cluster.each_char.all? { |char| self.class.glyph?(char) } ? cluster : "?" }.join
  end

  def self.glyph?(char)
    char == "\n" || cmap[char.ord].to_i.positive?
  end

  def self.cmap
    @cmap ||= TTFunk::File.open(FONTS.join("Inter-Regular.ttf")).cmap.unicode.first
  end

  private

  def account_name
    clean(@log.account.name)
  end

  def period_heading
    "#{@log.period.label} | #{@log.period.date_range_label}"
  end

  # --- Drawing ------------------------------------------------------------

  def draw_title_block(pdf)
    eyebrow, title, period, filters, generated = title_lines
    top = pdf.cursor

    pdf.text eyebrow, size: 8, style: :bold, color: COLORS[:slate_500], character_spacing: 0.8
    pdf.move_down 4
    pdf.text title, size: 22, style: :bold, color: COLORS[:brand_900]
    pdf.move_down 4
    pdf.text period, size: 11, color: COLORS[:slate_700]
    pdf.move_down 2
    pdf.text filters, size: 9, color: COLORS[:slate_500]
    pdf.text_box generated, at: [ pdf.bounds.right - 220, top ], width: 220, align: :right, size: 8, color: COLORS[:slate_500]

    pdf.move_down 10
    pdf.stroke_color COLORS[:brand_700]
    pdf.line_width 1.5
    pdf.stroke_horizontal_rule
    pdf.move_down 16
  end

  def draw_summary(pdf)
    figures = summary_figures
    gap = 8
    width = (pdf.bounds.width - (gap * (figures.size - 1))) / figures.size
    height = 46
    top = pdf.cursor

    pdf.line_width 0.75
    pdf.stroke_color COLORS[:slate_200]
    figures.each_with_index do |(label, value), index|
      x = index * (width + gap)
      pdf.stroke_rounded_rectangle [ x, top ], width, height, 4
      pdf.text_box label, at: [ x + 9, top - 9 ], width: width - 18, size: 7.5, color: COLORS[:slate_500]
      pdf.text_box value, at: [ x + 9, top - 21 ], width: width - 18, size: 16, style: :bold, color: COLORS[:slate_900],
                          overflow: :shrink_to_fit, height: 20
    end
    pdf.move_down height + 6
    pdf.text totals_note, size: 7.5, color: COLORS[:slate_500]
    pdf.move_down 18
  end

  # Workload by host, events by type, and events by region in three
  # columns - or one after another when a column wouldn't fit the page.
  def draw_breakdowns(pdf)
    gap = 24
    widths = [ 330, 0, 0 ]
    widths[1] = widths[2] = (pdf.bounds.width - widths[0] - (gap * 2)) / 2
    sections = [
      [ "Workload by host", breakdown_table(pdf, [ "Host", "Events", "Weekend", "Miles", "Drive hrs" ], host_rows, widths[0]) ],
      [ "By event type", breakdown_table(pdf, [ "Event type", "Events" ], type_rows, widths[1]) ],
      [ "By region", breakdown_table(pdf, [ "Region", "Events" ], region_rows, widths[2]) ]
    ]
    top = pdf.cursor

    if sections.all? { |_, table| table.height + 20 <= top }
      x = 0
      sections.each_with_index do |(heading, table), index|
        pdf.bounding_box([ x, top ], width: widths[index]) do
          section_heading(pdf, heading)
          table.draw
        end
        x += widths[index] + gap
      end
    else
      sections.each do |heading, table|
        pdf.start_new_page if pdf.cursor < 80 # keep a heading with its first rows
        section_heading(pdf, heading)
        table.draw
        pdf.move_down 18
      end
    end
  end

  def breakdown_table(pdf, headers, rows, width)
    rows = [ [ { content: "No hosted events.", colspan: headers.size, text_color: COLORS[:slate_400] } ] ] if rows.empty?
    pdf.make_table([ headers ] + rows, width: width, header: true, cell_style: base_cell_style.merge(padding: [ 4, 6, 4, 6 ])) do |table|
      style_header(table)
      table.columns(1..-1).align = :right
      table.row(0).columns(0).align = :left
    end
  end

  def draw_log(pdf)
    section_heading(pdf, "Event log | #{pluralize(@log.events.size, 'event')}")

    rows = log_rows
    if rows.empty?
      pdf.move_down 6
      pdf.text "No events in this period.", size: 9, color: COLORS[:slate_400]
      return
    end

    # The last event goes in a second table with the totals, so the
    # totals row never lands on a page by itself: when the pair doesn't
    # fit under the main table they move to a new page together, under a
    # fresh header.
    log_table(pdf, rows[0...-1]).draw if rows.size > 1
    tail = log_table(pdf, rows.last(1), header: rows.size == 1, totals: true)
    if tail.height > pdf.cursor && rows.size > 1
      pdf.start_new_page
      tail = log_table(pdf, rows.last(1), header: true, totals: true)
    end
    tail.draw
  end

  def log_table(pdf, rows, header: true, totals: false)
    data = header ? [ LOG_HEADERS ] : []
    styles = []
    rows.each do |row|
      muted = row[:event].cancelled? || row[:event].unassigned?
      cells = row[:cells].dup
      cells[1] = { content: event_markup(row[:event], muted), inline_format: true }
      data << cells
      styles << [ data.size - 1, :event, muted, row[:notes].present? ]
      next if row[:notes].blank?

      data << [ { content: row[:notes], colspan: LOG_HEADERS.size } ]
      styles << [ data.size - 1, :notes, muted, false ]
    end
    data << [ { content: totals_cells.first, colspan: 6 }, *totals_cells.drop(1) ] if totals

    pdf.make_table(data, column_widths: LOG_COLUMN_WIDTHS, header: header, cell_style: base_cell_style) do |table|
      table.columns(NUMERIC_LOG_COLUMNS).align = :right
      style_header(table) if header

      styles.each do |index, kind, muted, has_notes|
        row = table.row(index)
        row.text_color = COLORS[:slate_400] if muted
        if kind == :notes
          row.padding = [ 0, 6, 6, LOG_COLUMN_WIDTHS.first + 6 ]
          row.size = 7
          row.text_color = muted ? COLORS[:slate_400] : COLORS[:slate_500]
        elsif has_notes
          row.borders = []
        end
      end
      style_totals(table.row(-1)) if totals
    end
  end

  def style_totals(row)
    row.font_style = :bold
    row.borders = [ :top ]
    row.border_top_width = 1
    row.border_top_color = COLORS[:slate_400]
    row.text_color = COLORS[:slate_900]
  end

  def base_cell_style
    { size: 7.5, padding: [ 5, 6, 5, 6 ], borders: [ :bottom ], border_width: 0.5,
      border_color: COLORS[:slate_200], text_color: COLORS[:slate_700] }
  end

  def style_header(table)
    header = table.row(0)
    header.font_style = :bold
    header.size = 6.5
    header.text_color = COLORS[:slate_500]
    header.border_color = COLORS[:slate_400]
    header.border_width = 0.75
    header.padding = [ 4, 6, 4, 6 ]
  end

  def section_heading(pdf, text)
    pdf.text text, size: 10, style: :bold, color: COLORS[:slate_900]
    pdf.move_down 6
  end

  def draw_footer(pdf)
    footer = "#{account_name} | Event log | #{period_heading}"
    pdf.repeat(:all) do
      pdf.draw_text footer, at: [ 0, -22 ], size: 7, color: COLORS[:slate_500]
    end
    pdf.number_pages "Page <page> of <total>", at: [ pdf.bounds.right - 150, -15 ], width: 150, align: :right,
                                                size: 7, color: COLORS[:slate_500]
  end

  # --- Formatting -----------------------------------------------------------

  # Title in semibold over the reference code, for the Event cell.
  def event_markup(event, muted)
    title_color = muted ? COLORS[:slate_400] : COLORS[:slate_900]
    "<color rgb='#{title_color}'><b>#{escape(clean(event.title))}</b></color>\n" \
      "<color rgb='#{muted ? COLORS[:slate_300] : COLORS[:slate_500]}'>#{event.reference_code}</color>"
  end

  # Prawn's inline format only decodes these three entities.
  def escape(text)
    text.gsub("&", "&amp;").gsub("<", "&lt;").gsub(">", "&gt;")
  end

  def location(event)
    lines = [ event.city.presence, ("#{event.county} County" if event.county.present?) ].compact
    lines.any? ? clean(lines.join("\n")) : EMPTY
  end

  def hosts(event)
    assignments = event.host_assignments
    return "Unassigned" if assignments.empty?

    clean(assignments.map { |a| "#{a.host_name} (#{a.role_primary? ? 'primary' : 'secondary'})" }.join("\n"))
  end

  def overnight(event)
    return EMPTY unless event.overnight_approved?

    event.travel_date ? "Travel #{event.travel_date.strftime("%b %-d")}" : "Yes"
  end

  def notes(event)
    text = clean(event.general_notes).strip
    return if text.blank?

    text = "#{text.first(MAX_NOTE_LENGTH).rstrip}… (continued in the app, #{event.reference_code})" if text.length > MAX_NOTE_LENGTH
    "Notes: #{text}"
  end

  def status_label(status)
    EventFiltersHelper::STATUS_LABELS.fetch(status, status.humanize)
  end

  def drive_time(minutes)
    return if minutes.nil?

    hours, mins = minutes.divmod(60)
    hours.positive? ? "#{delimited(hours)}h #{mins}m" : "#{mins}m"
  end

  def delimited(number)
    ActiveSupport::NumberHelper.number_to_delimited(number)
  end

  def pluralize(count, noun)
    "#{delimited(count)} #{count == 1 ? noun : noun.pluralize}"
  end
end
