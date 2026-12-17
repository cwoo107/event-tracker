class CreateExternalCalendarEvents < ActiveRecord::Migration[8.1]
  def change
    # Events that originated in Google Calendar, shown on the app calendar.
    create_table :external_calendar_events do |t|
      t.references :account, null: false, foreign_key: true, index: true
      t.string :google_event_id, null: false
      t.string :title
      t.text :description
      t.string :location
      t.datetime :starts_at
      t.datetime :ends_at
      t.boolean :all_day, default: false, null: false
      t.string :html_link
      t.string :status
      t.timestamps
    end
    add_index :external_calendar_events, [ :account_id, :google_event_id ], unique: true
    add_index :external_calendar_events, [ :account_id, :starts_at ]
  end
end
