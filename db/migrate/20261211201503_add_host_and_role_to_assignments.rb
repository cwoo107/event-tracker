class AddHostAndRoleToAssignments < ActiveRecord::Migration[8.1]
  def up
    # The host: lets a non-liaison account member (coordinator/admin) be
    # assigned to an event. Liaison-backed assignments mirror liaison.user_id.
    add_reference :assignments, :user, foreign_key: true, index: true, null: true
    execute <<~SQL
      UPDATE assignments
      SET user_id = liaisons.user_id
      FROM liaisons
      WHERE liaisons.id = assignments.liaison_id
    SQL
    change_column_null :assignments, :user_id, false
    add_index :assignments, [ :user_id, :active ]

    change_column_null :assignments, :liaison_id, true

    # primary: 0, secondary: 1. Among an event's active assignments the
    # earliest-created is primary; the rest become secondary. Inactive
    # (historical) rows keep the default.
    add_column :assignments, :role, :integer, default: 0, null: false
    execute <<~SQL
      UPDATE assignments
      SET role = 1
      FROM (
        SELECT id, ROW_NUMBER() OVER (PARTITION BY event_id ORDER BY created_at, id) AS position
        FROM assignments
        WHERE active = TRUE
      ) ranked
      WHERE ranked.id = assignments.id AND ranked.position > 1
    SQL

    # At most one active primary per event.
    add_index :assignments, :event_id, unique: true, where: "active = TRUE AND role = 0",
                                       name: "index_assignments_on_event_id_one_active_primary"
  end

  def down
    remove_index :assignments, name: "index_assignments_on_event_id_one_active_primary"
    remove_column :assignments, :role
    execute "DELETE FROM assignments WHERE liaison_id IS NULL"
    change_column_null :assignments, :liaison_id, false
    remove_index :assignments, [ :user_id, :active ]
    remove_reference :assignments, :user, foreign_key: true, index: true
  end
end
