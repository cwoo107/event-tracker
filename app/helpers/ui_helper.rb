# Shared button class strings (STYLE_GUIDE.md, "Buttons"), so views call
# btn_class(:primary) instead of repeating the Tailwind string and every
# button of a kind can only drift in one place.
#
# The `native:` classes only apply inside the Ruby Native app: there a
# control is a thumb target, so primary actions grow to the 44pt minimum and
# fields to 16px text (below that iOS zooms the page on focus). The web keeps
# the dense 13px shell.
module UiHelper
  NATIVE_TOUCH_TARGET = "native:min-h-11 native:text-[15px]".freeze

  BUTTON_CLASSES = {
    cta: "flex items-center justify-center gap-1.5 bg-lime-400 hover:bg-lime-500 text-brand-900 text-[13px] font-semibold " \
         "px-3.5 py-2 rounded-md shadow-sm shadow-lime-400/30 cursor-pointer border-0 #{NATIVE_TOUCH_TARGET}",
    primary: "bg-brand-700 hover:bg-brand-800 active:bg-brand-800 text-white text-[13px] font-semibold px-4 py-2.5 rounded-md " \
             "cursor-pointer border-0 #{NATIVE_TOUCH_TARGET}",
    secondary: "text-[12px] font-medium text-brand-700 hover:text-brand-800 border border-slate-200 rounded-md " \
               "px-2.5 py-1.5 bg-white cursor-pointer",
    text: "text-[12px] font-medium text-brand-700 hover:text-brand-800 bg-transparent border-0 cursor-pointer",
    quiet: "text-[13px] font-medium text-slate-500 hover:text-slate-700 bg-transparent border-0 cursor-pointer",
    danger: "text-[12px] text-slate-400 hover:text-rose-600 bg-transparent border-0 cursor-pointer"
  }.freeze

  FLASH_CLASSES = {
    notice: "py-2 px-3 bg-green-50 text-green-700 text-[13px] native:text-[15px] font-medium rounded-md",
    alert: "py-2 px-3 bg-red-50 text-red-700 text-[13px] native:text-[15px] font-medium rounded-md"
  }.freeze

  def btn_class(kind = :primary)
    BUTTON_CLASSES.fetch(kind)
  end

  # Every text input, select and textarea in the app. 16px + taller padding
  # in the app makes a ~46px field: no focus zoom, an easy thumb target.
  def form_field_class
    "w-full px-3 py-2 text-[13px] rounded-md border border-slate-200 bg-white " \
      "focus:outline-none focus:ring-2 focus:ring-brand-600/20 focus:border-brand-600 " \
      "native:py-2.5 native:text-base"
  end

  def form_label_class
    "block text-[13px] native:text-[14px] font-medium text-slate-700 mb-1"
  end

  # An inline flash banner for pages that show a message next to the thing
  # it's about (the sign-in form's "Try another email address or password").
  # Rendering one marks that kind as shown, so the layout doesn't also toast
  # it in the app - see NativeShellHelper#native_flash_toast_tag.
  def flash_banner(kind, class_name: nil)
    message = flash[kind]
    return if message.blank?

    content_for(:"inline_flash_#{kind}", "shown")
    tag.p(message, id: kind, class: [ FLASH_CLASSES.fetch(kind), class_name ], role: (kind == :alert ? "alert" : "status"))
  end
end
