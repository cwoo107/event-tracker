# Shared button class strings (STYLE_GUIDE.md, "Buttons"), so views call
# btn_class(:primary) instead of repeating the Tailwind string and every
# button of a kind can only drift in one place.
module UiHelper
  BUTTON_CLASSES = {
    cta: "flex items-center justify-center gap-1.5 bg-lime-400 hover:bg-lime-500 text-brand-900 text-[13px] font-semibold " \
         "px-3.5 py-2 rounded-md shadow-sm shadow-lime-400/30 cursor-pointer border-0",
    primary: "bg-brand-700 hover:bg-brand-800 text-white text-[13px] font-semibold px-4 py-2.5 rounded-md " \
             "cursor-pointer border-0",
    secondary: "text-[12px] font-medium text-brand-700 hover:text-brand-800 border border-slate-200 rounded-md " \
               "px-2.5 py-1.5 bg-white cursor-pointer",
    text: "text-[12px] font-medium text-brand-700 hover:text-brand-800 bg-transparent border-0 cursor-pointer",
    quiet: "text-[13px] font-medium text-slate-500 hover:text-slate-700 bg-transparent border-0 cursor-pointer",
    danger: "text-[12px] text-slate-400 hover:text-rose-600 bg-transparent border-0 cursor-pointer"
  }.freeze

  def btn_class(kind = :primary)
    BUTTON_CLASSES.fetch(kind)
  end
end
