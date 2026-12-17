class AddReturnDriveToEvents < ActiveRecord::Migration[8.1]
  def up
    # The leg from this event back to headquarters. The existing
    # drive_* columns become the inbound leg only.
    add_column :events, :return_drive_distance_meters, :integer
    add_column :events, :return_drive_time_seconds, :integer
    add_column :events, :return_drive_route_geometry, :jsonb

    # Historical totals were computed as one-way x 2, so copying the
    # one-way figures into the return leg preserves them exactly.
    execute <<~SQL
      UPDATE events
      SET return_drive_distance_meters = drive_distance_meters,
          return_drive_time_seconds = drive_time_seconds
    SQL
  end

  def down
    remove_column :events, :return_drive_route_geometry
    remove_column :events, :return_drive_time_seconds
    remove_column :events, :return_drive_distance_meters
  end
end
