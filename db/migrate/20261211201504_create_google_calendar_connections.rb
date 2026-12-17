class CreateGoogleCalendarConnections < ActiveRecord::Migration[8.1]
  def change
    create_table :google_calendar_connections do |t|
      t.references :account, null: false, foreign_key: true, index: { unique: true }
      t.references :connected_by, null: true, foreign_key: { to_table: :users }, index: true
      t.string :google_email
      t.string :calendar_id
      t.string :calendar_name
      t.text :refresh_token
      t.text :access_token
      t.datetime :access_token_expires_at
      t.string :sync_token
      t.datetime :last_synced_at
      t.string :last_sync_error
      t.timestamps
    end
  end
end
