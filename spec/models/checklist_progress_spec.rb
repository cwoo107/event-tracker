require "rails_helper"

RSpec.describe ChecklistProgress do
  let(:event) { create(:event) }

  def add_item(checked:)
    create(:event_material_item, event: event, checked: checked,
                                 material_item: create(:material_item, account: event.account))
  end

  it "has nothing to show for an event with no materials" do
    progress = described_class.for(event)

    expect(progress.any?).to be(false)
    expect(progress.complete?).to be(false)
    expect(progress.percent).to eq(0)
  end

  it "counts checked items against the total" do
    add_item(checked: true)
    2.times { add_item(checked: false) }

    progress = described_class.for(event.reload)

    expect([ progress.checked, progress.total, progress.percent ]).to eq([ 1, 3, 33 ])
    expect(progress.complete?).to be(false)
  end

  it "is complete once everything is packed" do
    2.times { add_item(checked: true) }

    expect(described_class.for(event.reload).complete?).to be(true)
  end
end
