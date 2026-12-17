require "rails_helper"

RSpec.describe GoogleCalendar::Pull do
  let(:connection) { create(:google_calendar_connection, sync_token: nil) }
  let(:account) { connection.account }
  let(:client) { instance_double(GoogleCalendar::Client) }
  let(:pull) { described_class.new(connection, client: client) }

  it "does a bounded full sync first, across pages, and stores the sync token" do
    allow(client).to receive(:list_events).with(hash_including(page_token: nil, time_min: kind_of(Time), time_max: kind_of(Time)))
                                          .and_return(google_page([ google_item(id: "g-1") ], next_page_token: "p2"))
    allow(client).to receive(:list_events).with(hash_including(page_token: "p2"))
                                          .and_return(google_page([ google_item(id: "g-2") ], next_sync_token: "tok-1"))

    pull.run!

    expect(account.external_calendar_events.pluck(:google_event_id)).to contain_exactly("g-1", "g-2")
    expect(connection.reload).to have_attributes(sync_token: "tok-1", last_sync_error: nil)
    expect(connection.last_synced_at).to be_within(5.seconds).of(Time.current)
  end

  it "prunes imported events a full sync no longer returns" do
    create(:external_calendar_event, account: account, google_event_id: "g-stale")
    allow(client).to receive(:list_events).and_return(google_page([ google_item(id: "g-1") ]))

    pull.run!

    expect(account.external_calendar_events.pluck(:google_event_id)).to eq([ "g-1" ])
  end

  it "syncs incrementally with the stored token without pruning" do
    connection.update!(sync_token: "tok-1")
    create(:external_calendar_event, account: account, google_event_id: "g-keep")
    allow(client).to receive(:list_events).with(page_token: nil, sync_token: "tok-1")
                                          .and_return(google_page([], next_sync_token: "tok-2"))

    pull.run!

    expect(connection.reload.sync_token).to eq("tok-2")
    expect(account.external_calendar_events.pluck(:google_event_id)).to eq([ "g-keep" ])
  end

  it "falls back to a full sync when Google expires the sync token" do
    connection.update!(sync_token: "expired")
    allow(client).to receive(:list_events).with(page_token: nil, sync_token: "expired").and_raise(GoogleCalendar::SyncTokenExpired)
    allow(client).to receive(:list_events).with(hash_including(time_min: kind_of(Time)))
                                          .and_return(google_page([ google_item(id: "g-1") ], next_sync_token: "fresh"))

    pull.run!

    expect(connection.reload.sync_token).to eq("fresh")
  end

  it "records other errors on the connection and re-raises for the job to retry" do
    allow(client).to receive(:list_events).and_raise(GoogleCalendar::TransientError, "Rate limit exceeded")

    expect { pull.run! }.to raise_error(GoogleCalendar::TransientError)
    expect(connection.reload.last_sync_error).to eq("Rate limit exceeded")
  end
end
