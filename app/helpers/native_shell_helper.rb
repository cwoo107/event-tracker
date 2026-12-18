# The layout's side of the Ruby Native shell: the hidden signals that tell
# the native app who is signed in, which chrome to show, and what to badge
# or toast. Each one is cheap to render and inert in a browser.
module NativeShellHelper
  ALERT_TOAST_ICONS = { ios: "exclamationmark.circle.fill", android: "error" }.freeze

  # Who the app is showing screens for. User *and* account, so both signing
  # out and switching organizations reset every tab rather than leaving the
  # previous account's screens alive behind the tab bar. Signed-out pages
  # render it blank on purpose: that's how the app learns of a sign-out.
  def native_shell_identity_tag
    native_identity_tag([ Current.user&.id, Current.account&.id ])
  end

  # The Requests tab badge: the current account's events still waiting on a
  # liaison - the same set the Requests screen lists. Always rendered with a
  # number, because a 0 is what clears the badge once the queue is empty.
  # Only the tab is badged (not the app icon), and only for the people who
  # triage: a liaison can't act on the queue, so for them it would be a
  # badge they could never clear.
  def native_requests_badge_tag
    native_badge_tag(tab: requests_awaiting_assignment_count)
  end

  def requests_awaiting_assignment_count
    return 0 if Current.liaison?

    Current.account.events_awaiting_assignment.count
  end

  # Flash messages become native toasts in the app. An alert wins over a
  # notice (the app has one toast slot), and a kind the page already showed
  # inline with UiHelper#flash_banner is skipped, so a message never appears
  # twice. Browsers get nothing from this; their flash stays as each page
  # renders it.
  def native_flash_toast_tag
    if flash[:alert].present? && !content_for?(:inline_flash_alert)
      native_toast_tag(flash[:alert], icons: ALERT_TOAST_ICONS)
    elsif flash[:notice].present? && !content_for?(:inline_flash_notice)
      native_toast_tag(flash[:notice])
    end
  end

  # The four signed-out screens (sign in, sign up, forgot/reset password).
  # In the app they share one modal that can't be swiped away - there's
  # nothing behind it to go back to until someone signs in - and they're
  # form pages, so Back after signing in skips them. The navbar title is
  # blank: the screen's own heading names it, and without a navbar signal
  # the bar would fall back to the page's whole <title>.
  def native_auth_screen_tags
    safe_join([ native_form_tag, native_presentation_tag(:modal, dismissible: false), native_navbar_tag("") ])
  end
end
