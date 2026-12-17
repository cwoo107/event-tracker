FactoryBot.define do
  factory :external_calendar_event do
    account { association :account }
    sequence(:google_event_id) { |n| "google-event-#{n}" }
    title { "Board meeting" }
    starts_at { 1.week.from_now.change(hour: 9) }
    ends_at { 1.week.from_now.change(hour: 10) }
    all_day { false }
    status { "confirmed" }
    html_link { "https://www.google.com/calendar/event?eid=abc" }
  end
end
