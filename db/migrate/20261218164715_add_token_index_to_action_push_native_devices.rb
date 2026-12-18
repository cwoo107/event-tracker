# The device-registration endpoint looks devices up by token, and a token
# belongs to exactly one app install - so one row per token, enforced here
# (ApplicationPushDevice hands a token over when its phone changes hands).
class AddTokenIndexToActionPushNativeDevices < ActiveRecord::Migration[8.1]
  def change
    add_index :action_push_native_devices, :token, unique: true
  end
end
