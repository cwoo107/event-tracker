# One push notification about an event, sent to every device each
# recipient has registered with the native app. Tapping it opens the
# event (`path` is what Ruby Native's tap handler reads) by way of
# open_event_path, which first switches to the event's organization when
# the app is working in another one of theirs.
#
# Recipients without a deliverable device - no app installed, or no
# Apple/Firebase credentials configured yet (see
# ApplicationPushDevice.deliverable) - are skipped without enqueuing
# anything, so this is a silent no-op until push is set up.
#
# Someone who belongs to more than one account gets the event's account
# name on the end of the body, since the same event title can mean
# different things in different accounts.
class EventPush
  include Rails.application.routes.url_helpers

  # "Sat, Mar 14, 10:00 AM". Event times are wall-clock (see Event), so
  # they're formatted as stored, like the emails do.
  def self.time_label(time)
    time.strftime("%a, %b %-d, %-l:%M %p")
  end

  # The most recognizable name for where the event is.
  def self.place_label(event)
    event.venue_name.presence || event.city.presence || event.address
  end

  attr_reader :event, :title, :body

  def initialize(event:, title:, body:)
    @event, @title, @body = event, title, body
  end

  # `recipients` is an array or relation of Users. Two queries however
  # many recipients there are: their devices, and which of them belong to
  # more than one account.
  def deliver_later_to(recipients)
    devices = ApplicationPushDevice.deliverable.where(owner: recipients).to_a
    return if devices.empty?

    multi_account_user_ids = AccountMembership.where(user_id: devices.map(&:owner_id).uniq)
                                              .group(:user_id).having("COUNT(*) > 1").pluck(:user_id)

    devices.group_by(&:owner_id).each do |user_id, user_devices|
      notification(name_account: user_id.in?(multi_account_user_ids)).deliver_later_to(user_devices)
    end
  end

  private

  def notification(name_account:)
    ApplicationPushNotification
      .with_data(path: open_event_path(event))
      .new(
        title: title,
        body: name_account ? "#{body} · #{event.account.name}" : body,
        # Groups an event's notifications together in Notification Center.
        thread_id: "event-#{event.id}",
        sound: "default"
      )
  end
end
