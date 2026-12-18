require "rails_helper"

RSpec.describe UiHelper, type: :helper do
  describe "#form_field_class" do
    it "keeps 13px on the web and goes to 16px in the app, below which iOS zooms on focus" do
      expect(helper.form_field_class).to include("text-[13px]", "native:text-base")
    end
  end

  describe "#btn_class" do
    it "gives primary actions a 44pt touch target in the app" do
      expect(helper.btn_class(:primary)).to include("native:min-h-11")
      expect(helper.btn_class(:cta)).to include("native:min-h-11")
    end
  end

  describe "#flash_banner" do
    it "renders nothing without a message" do
      expect(helper.flash_banner(:alert)).to be_nil
    end

    it "renders the message and marks the kind as shown inline" do
      flash[:alert] = "Try again later."

      html = helper.flash_banner(:alert, class_name: "mb-5")

      expect(html).to include("Try again later.", 'role="alert"', "mb-5")
      expect(helper.content_for?(:inline_flash_alert)).to be(true)
    end
  end
end
