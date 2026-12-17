FactoryBot.define do
  factory :google_calendar_connection do
    account { association :account }
    connected_by { association :user, :admin, account: account }
    google_email { "events@usanmarketing.example" }
    calendar_id { "primary" }
    calendar_name { "USAN Events" }
    refresh_token { "test-refresh-token" }
    access_token { "test-access-token" }
    access_token_expires_at { 1.hour.from_now }
  end
end
