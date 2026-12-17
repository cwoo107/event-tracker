class AddNotesTravelAndChainingToEvents < ActiveRecord::Migration[8.1]
  def change
    # Free-form notes box. Not `notes` - Event already has_many :notes (the
    # activity-thread model).
    add_column :events, :general_notes, :text
    # Only meaningful when overnight_approved (Event clears it otherwise).
    add_column :events, :travel_date, :date

    # "This event's drive starts from that earlier event rather than HQ."
    add_reference :events, :previous_event, foreign_key: { to_table: :events, on_delete: :nullify }, index: true, null: true
  end
end
