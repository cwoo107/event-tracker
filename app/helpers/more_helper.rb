# The More tab's settings-list rows: an icon on a colored tile (the iOS
# Settings pattern, so each row is recognizable at a glance), then a label
# and a chevron. One place decides what each icon is and which tile color a
# kind of row gets.
module MoreHelper
  # Lucide-style strokes (STYLE_GUIDE.md: inline SVG, no icon font).
  MORE_ICONS = {
    profile: '<path d="M19 21v-2a4 4 0 0 0-4-4H9a4 4 0 0 0-4 4v2"/><circle cx="12" cy="7" r="4"/>',
    liaisons: '<path d="M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2"/><circle cx="9" cy="7" r="4"/>' \
              '<path d="M22 21v-2a4 4 0 0 0-3-3.87"/><path d="M16 3.13a4 4 0 0 1 0 7.75"/>',
    dashboard: '<path d="M3 3v18h18"/><path d="M18 17V9"/><path d="M13 17V5"/><path d="M8 17v-3"/>',
    assignment_settings: '<path d="M21 4h-7M10 4H3M21 12h-9M8 12H3M21 20h-5M12 20H3M14 2v4M8 10v4M16 18v4"/>',
    account_settings: '<rect width="16" height="20" x="4" y="2" rx="2"/><path d="M9 22v-4h6v4"/>' \
                      '<path d="M8 6h.01M12 6h.01M16 6h.01M8 10h.01M12 10h.01M16 10h.01M8 14h.01M12 14h.01M16 14h.01"/>',
    switch_account: '<path d="M8 3 4 7l4 4"/><path d="M4 7h16"/><path d="m16 21 4-4-4-4"/><path d="M20 17H4"/>',
    new_account: '<path d="M12 5v14M5 12h14"/>',
    privacy: '<path d="M20 13c0 5-3.5 7.5-7.66 8.95a1 1 0 0 1-.67-.01C7.5 20.5 4 18 4 13V6a1 1 0 0 1 1-1c2 0 ' \
             '4.5-1.2 6.24-2.72a1.17 1.17 0 0 1 1.52 0C14.51 3.81 17 5 19 5a1 1 0 0 1 1 1z"/><path d="m9 12 2 2 4-4"/>',
    sign_out: '<path d="M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4"/><path d="m16 17 5-5-5-5"/><path d="M21 12H9"/>',
    delete_account: '<path d="M3 6h18"/><path d="M19 6v14a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2V6"/>' \
                    '<path d="M8 6V4a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v2"/>'
  }.freeze

  MORE_TILE_CLASSES = {
    brand: "bg-brand-700 text-white",
    accent: "bg-brand-600 text-white",
    lime: "bg-lime-400 text-brand-900",
    neutral: "bg-slate-500 text-white",
    danger: "bg-rose-600 text-white"
  }.freeze

  def more_icon_tile(icon, tone)
    tag.span(class: "flex-none flex items-center justify-center w-8 h-8 rounded-lg #{MORE_TILE_CLASSES.fetch(tone)}",
             aria: { hidden: true }) do
      tag.svg(MORE_ICONS.fetch(icon).html_safe, width: 17, height: 17, viewBox: "0 0 24 24", fill: "none",
              stroke: "currentColor", stroke_width: 2, stroke_linecap: "round", stroke_linejoin: "round")
    end
  end

  def more_role_label(membership)
    membership&.role&.humanize
  end
end
