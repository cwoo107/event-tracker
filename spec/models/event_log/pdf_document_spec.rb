require "rails_helper"

RSpec.describe EventLog::PdfDocument do
  let(:account) { create(:account, name: "Test Utility Alliance") }
  let(:admin) { create(:user, :admin, account: account) }
  let!(:liaison) { create(:liaison, account: account) }
  let(:today) { Date.new(2026, 6, 30) }
  let(:log) { EventLog.new(account: account, params: { range: "month", month: "2026-06" }, reference_date: today) }
  let(:document) { described_class.new(log) }

  def log_event(day: 10, **attributes)
    starts_at = Time.zone.local(2026, 6, day, 9)
    event = create(:event, account: account, starts_at: starts_at, ends_at: starts_at + 2.hours, city: "Woodland", county: "Yolo",
                           **attributes)
    event.assign_to!(liaison, by: admin)
    event
  end

  def page_count(pdf)
    pdf.scan(%r{/Type /Page\b}).size
  end

  it "renders a PDF with a summary page and the log" do
    log_event(title: "Ag field day", estimated_attendees: 120, drive_distance_meters: 80_467, return_drive_distance_meters: 80_467,
              drive_time_seconds: 3600, return_drive_time_seconds: 3600, general_notes: "Bring the dig-site trailer.")

    pdf = document.render

    expect(pdf).to start_with("%PDF")
    expect(page_count(pdf)).to eq(2)
    title = "Test Utility Alliance event log, June 2026 | Jun 1 – Jun 30, 2026"
    expect(pdf).to include("/Title <feff#{title.encode('UTF-16BE').unpack1('H*')}>") # document info, UTF-16
  end

  it "prints the title block, figures, and breakdowns" do
    log_event(estimated_attendees: 1200)

    expect(document.title_lines).to eq([ "TEST UTILITY ALLIANCE", "Event log", "June 2026 | Jun 1 – Jun 30, 2026",
                                         "All hosts | All event types | All statuses", "Generated #{log.generated_at.strftime('%b %-d, %Y, %H:%M')}" ])
    expect(document.summary_figures).to include([ "Events hosted", "1" ], [ "Attendance", "1,200" ])
    expect(document.host_rows).to eq([ [ liaison.name, "1", "0", "0", "0" ] ])
    expect(document.region_rows).to eq([ [ "Sacramento Valley", "1" ] ])
  end

  it "prints one row per event with hosts, drive, overnight, and full notes" do
    notes = "Gate code 4411. " * 40
    event = log_event(title: "Ag field day", estimated_attendees: 1200, overnight_approved: true, travel_date: Date.new(2026, 6, 9),
                      drive_distance_meters: 80_467, return_drive_distance_meters: 80_467,
                      drive_time_seconds: 3600, return_drive_time_seconds: 3720, general_notes: notes)

    row = document.log_rows.sole

    expect(row[:cells]).to eq([ "Wed, Jun 10, 2026\n09:00–11:00", "Ag field day\n#{event.reference_code}", event.event_type.name,
                                "Woodland\nYolo County", "#{liaison.name} (primary)", "Assigned", "1,200", "100", "2h 2m", "Travel Jun 9" ])
    expect(row[:notes]).to eq("Notes: #{notes.strip}")
    expect(document.totals_cells).to eq([ "Totals | 1 hosted event", "1,200", "100", "2h 2m", "1" ])
  end

  it "flags listed-but-untotaled events in the note" do
    log_event
    starts_at = Time.zone.local(2026, 6, 11, 9)
    create(:event, account: account, starts_at: starts_at, ends_at: starts_at + 1.hour, status: :cancelled)

    expect(document.totals_note).to end_with("Also listed but not totaled: 1 cancelled.")
  end

  it "renders an empty period" do
    pdf = document.render

    expect(pdf).to start_with("%PDF")
    expect(page_count(pdf)).to eq(2)
    expect(document.log_rows).to be_empty
    expect(document.host_rows).to eq([ [ liaison.name, "0", "0", "0", "0" ] ])
  end

  it "never raises on characters the font can't draw" do
    log_event(title: "Fiesta de Seguridad – Niños 🎉 日本 <b>&amp;", general_notes: "tab\there\u0007 שלום\r\nnext line")

    expect { document.render }.not_to raise_error
    row = document.log_rows.sole
    expect(row[:cells][1]).to start_with("Fiesta de Seguridad – Niños ? ?? <b>&amp;")
    expect(row[:notes]).to eq("Notes: tab here ????\nnext line")
  end

  it "caps a very long note and handles hundreds of rows" do
    long = log_event(day: 1, general_notes: "x" * 50_000)
    250.times { |i| log_event(day: (i % 28) + 2, title: "Event #{i}") }

    pdf = document.render

    notes = document.log_rows.find { |row| row[:event] == long }[:notes]
    expect(notes.length).to be < described_class::MAX_NOTE_LENGTH + 100
    expect(notes).to end_with("(continued in the app, #{long.reference_code})")
    expect(page_count(pdf)).to be > 5
  end
end
