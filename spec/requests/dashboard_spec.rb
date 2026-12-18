require "rails_helper"

RSpec.describe "Dashboard event log", type: :request do
  let(:account) { create(:account, name: "Home Org") }
  let(:admin) { create(:user, :admin, account: account) }
  let(:liaison) { create(:liaison, account: account) }
  let(:other_account) { create(:account) }

  before do
    account.seed_defaults!
    sign_in_as(admin)
  end

  def event_on(date, title:, account: self.account, host: nil, **attributes)
    starts_at = date.in_time_zone.change(hour: 9)
    event = create(:event, account: account, title: title, starts_at: starts_at, ends_at: starts_at + 2.hours, **attributes)
    event.assign_to!(host, by: admin) if host
    event
  end

  describe "GET /dashboard" do
    it "logs this year's events with totals and the operations section" do
      event_on(Date.current.beginning_of_year, title: "New Year Safety Day", host: liaison, estimated_attendees: 1234,
                                               general_notes: "Brought the dig-site trailer.")

      get dashboard_path

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Event log", "FY #{Date.current.year}", "New Year Safety Day", "Brought the dig-site trailer.",
                                       "1,234", "Workload by host", liaison.name, "Burnout watch", "Next 30 days")
    end

    it "applies the period and filters from the URL" do
      event_on(Date.new(2026, 3, 10), title: "March Event", host: liaison)
      event_on(Date.new(2026, 4, 10), title: "April Event", host: liaison)
      event_on(Date.new(2026, 3, 12), title: "Unassigned March Event")

      get dashboard_path(range: "custom", from: "2026-03-01", to: "2026-03-31", liaison: liaison.id)

      expect(response.body).to include("March Event")
      expect(response.body).not_to include("April Event", "Unassigned March Event")
      pdf_path = dashboard_path(range: "custom", from: "2026-03-01", to: "2026-03-31", liaison: liaison.id, format: :pdf)
      expect(response.body).to include("href=\"#{ERB::Util.html_escape(pdf_path)}\"")
    end

    it "shows an empty state for a quiet period" do
      get dashboard_path(range: "custom", from: "2020-01-01", to: "2020-01-31")

      expect(response.body).to include("No events in this period.")
    end

    it "never shows another account's events" do
      event_on(Date.current, title: "Other Org Event", account: other_account)

      get dashboard_path

      expect(response.body).not_to include("Other Org Event")
    end
  end

  describe "GET /dashboard in the app" do
    let(:native) { { "User-Agent" => "Ruby Native iOS/1.0/1 iOS/26.0/23A RubyNative/0.21.4" } }

    it "trades Print for a navbar PDF export that the app opens in its file viewer" do
      get dashboard_path(range: "quarter"), headers: native

      page = Nokogiri::HTML(response.body)
      button = page.at_css("[data-native-navbar='Dashboard'] [data-native-button]")
      expect(button["data-native-click"]).to eq("#dashboard-export-pdf")
      export = page.at_css("a#dashboard-export-pdf")
      expect(export["href"]).to eq(dashboard_path(range: "quarter", format: :pdf))
      expect(export["data-turbo"]).to be_nil
      expect(page.at_css("button[data-controller='print']").ancestors("div").first["class"]).to include("native-hidden")
    end

    it "replaces the screen on each filter change instead of stacking screens" do
      get dashboard_path, headers: native

      expect(Nokogiri::HTML(response.body).at_css("form[action='#{dashboard_path}']")["data-turbo-action"]).to eq("replace")
    end

    it "keeps the web's history entries and full-page PDF link" do
      get dashboard_path

      page = Nokogiri::HTML(response.body)
      expect(page.at_css("form[action='#{dashboard_path}']")["data-turbo-action"]).to eq("advance")
      expect(page.at_css("a#dashboard-export-pdf")["data-turbo"]).to eq("false")
    end
  end

  describe "GET /dashboard.pdf" do
    it "downloads the log as a PDF named for the period" do
      event_on(Date.new(2026, 3, 10), title: "March Event", host: liaison)

      get dashboard_path(format: :pdf, range: "custom", from: "2026-03-01", to: "2026-03-31")

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq("application/pdf")
      expect(response.headers["Content-Disposition"]).to include("attachment", "usan-event-log-2026-03-01-to-2026-03-31.pdf")
      expect(response.body).to start_with("%PDF")
    end

    it "builds the PDF from this account's filtered log only" do
      own = event_on(Date.new(2026, 3, 10), title: "Own Event", host: liaison, status: :completed)
      event_on(Date.new(2026, 3, 11), title: "Own Unassigned Event")
      event_on(Date.new(2026, 3, 10), title: "Other Org Event", account: other_account)
      documents = []
      allow(EventLog::PdfDocument).to receive(:new).and_wrap_original { |original, log| original.call(log).tap { documents << it } }

      get dashboard_path(format: :pdf, range: "custom", from: "2026-03-01", to: "2026-03-31", liaison: liaison.id)

      expect(response).to have_http_status(:ok)
      expect(documents.sole.log_rows.map { |row| row[:event] }).to eq([ own ])
      expect(documents.sole.title_lines).to include("Home Org".upcase)
    end

    it "renders an empty period" do
      get dashboard_path(format: :pdf, range: "custom", from: "2020-01-01", to: "2020-01-31")

      expect(response).to have_http_status(:ok)
      expect(response.body).to start_with("%PDF")
    end

    it "requires sign-in" do
      delete session_path

      get dashboard_path(format: :pdf)

      expect(response).to have_http_status(:redirect)
    end
  end
end
