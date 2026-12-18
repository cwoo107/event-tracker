require "rails_helper"

RSpec.describe NativeShellHelper, type: :helper do
  before { helper.request.user_agent = "Ruby Native iOS/1.0/1 iOS/26.0/23A RubyNative/0.21.4" }

  describe "#native_flash_toast_tag" do
    it "toasts a notice" do
      flash[:notice] = "Settings saved."

      expect(helper.native_flash_toast_tag).to include('data-native-toast-message="Settings saved."')
    end

    it "prefers the alert when there are both, since the app has one toast slot" do
      flash[:notice] = "Saved."
      flash[:alert] = "Couldn't reach Google Calendar."

      html = helper.native_flash_toast_tag

      expect(html).to include("Couldn&#39;t reach Google Calendar.")
      expect(html).to include('data-native-toast-icon="exclamationmark.circle.fill"')
    end

    it "skips a message the page already shows inline" do
      flash[:alert] = "Try another email address or password."
      helper.flash_banner(:alert)

      expect(helper.native_flash_toast_tag).to be_nil
    end
  end

  describe "#native_auth_screen_tags" do
    it "marks a form page presented in a modal that can't be dismissed" do
      html = helper.native_auth_screen_tags

      expect(html).to include("data-native-form")
      expect(html).to include('data-native-presentation="modal"', 'data-native-dismissible="false"')
    end
  end
end
