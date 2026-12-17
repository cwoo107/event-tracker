class AddGoogleSyncToEvents < ActiveRecord::Migration[8.1]
  def change
    add_column :events, :google_event_id, :string
    add_column :events, :google_travel_event_id, :string
    add_column :events, :google_synced_at, :datetime
    add_index :events, :google_event_id, unique: true, where: "google_event_id IS NOT NULL"
  end
end
