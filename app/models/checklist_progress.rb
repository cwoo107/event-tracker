# How far along an event's materials checklist is ("3 of 7 packed"). Built
# from the event_material_items collection rather than a COUNT query, so a
# list that preloads event_material_items reads it for free.
ChecklistProgress = Data.define(:checked, :total) do
  def self.for(event)
    items = event.event_material_items
    new(checked: items.count(&:checked?), total: items.size)
  end

  def any?
    total.positive?
  end

  def complete?
    any? && checked == total
  end

  def percent
    any? ? (checked * 100 / total) : 0
  end
end
