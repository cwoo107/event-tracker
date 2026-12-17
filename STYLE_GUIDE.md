<!--
  USAN internal app style guide - opt-in.
  To use it in another app, copy this file (and the styleguide/ folder beside it, which holds
  the texture SVGs for story surfaces) into that repo and tell Claude to follow it
  (for example, add "Follow styleguide.md for all UI work" to that repo's CLAUDE.md).
  Repos without this file don't use it.
-->

# USAN internal app style guide

This is the visual and interaction system from the **USAN Event Liaison Tracker** (`usan_events`).
Every USAN internal app should look like part of the same product family: quiet slate neutrals,
a deep forest-green brand, one loud lime call to action per screen, small dense type, thin borders,
no heavy shadows.

**The app shell is the default for everything.** Every screen people work in (indexes, forms, detail panels,
settings, admin, the working dashboard) uses the shell components and page patterns below, and nothing else.

[Story surfaces](#story-surfaces-secondary), from **USAN Wrapped** (`usan-wrapped`), are a secondary, opt-in layer for
the few places that need more design than the shell gives: presentation dashboards, marketing and landing pages,
recaps, and share images. They are never part of the application interface. When in doubt, use the shell.

**Before you write any UI, read this file in full. Then reread the section for the thing you are building:**

| Building… | Read |
|---|---|
| A new app, or the layout, nav, CSS, or head | [Starting a new app](#starting-a-new-app), then the [templates](#templates) |
| Buttons, inputs, badges, tables, cards, stat tiles, alerts, menus | [Components](#components) |
| A whole working page (index, dashboard, form, master/detail, auth) | [Page patterns](#page-patterns) |
| Labels, empty states, dates, numbers, confirmations | [Voice, copy, and formatting](#voice-copy-and-formatting) |
| Mobile, native app (Ruby Native), or email | [Mobile, native, and email](#mobile-native-and-email) |
| *Secondary:* a presentation dashboard, marketing page, recap, or share image | [Story surfaces](#story-surfaces-secondary) |

## Stack (don't change it)

- Rails 8, **Propshaft**, **importmap** (no Node bundler, no React)
- **tailwindcss-rails (Tailwind v4)** with an `@theme` block, no `tailwind.config.js`
- **Turbo** (frames for master/detail and panels) + **Stimulus** for every bit of JS
- Third-party browser libs (Chart.js, Mapbox GL) load as **plain `<script>` tags in the layout**, not importmap
  ESM pins. Their workers and globals break when re-exported through ESM CDNs.
- Inline SVG icons (Lucide-style strokes). No icon font, no icon gem.
- Font: **Inter** 400/500/600/700 from Google Fonts (add 800 if the app has story surfaces).

## The rules

1. **Tokens, not hex.** Use `brand-*`, `lime-*`, and Tailwind `slate-*`. Raw hex only for data-driven colors
   (per-record colors) and in email/Chart.js where classes can't reach.
2. **Type scale (app shell).** Body is `text-[14px]`; controls, table cells, and paragraphs are `text-[13px]`;
   meta is `text-[12px]`/`text-[11px]`; eyebrows are `text-[11px] font-semibold uppercase tracking-wide`;
   page titles are `text-xl font-semibold`. Nothing larger except stat values and page titles.
   (Story surfaces have their own scale; it never applies inside the shell.)
3. **One lime button per screen.** Lime is the "do the main thing" CTA. Other primaries are `brand-700`.
   Secondary is white with `border-slate-200`. Tertiary is a `text-brand-700` link.
4. **Borders over shadows.** Surfaces are `bg-white border border-slate-200 rounded-lg`; inner dividers
   `divide-slate-100`. Shadows only on floating things: dropdowns (`shadow-lg`), the bottom sheet, the lime CTA's
   `shadow-sm shadow-lime-400/30`.
5. **Radius:** `rounded-md` controls, `rounded-lg` cards and tables, `rounded-full` avatars/dots/pills, `rounded`
   tiny badges.
6. **Canvas `bg-slate-50`, surfaces white.** Header, sidebars, and cards are white.
7. **Selected = `bg-brand-50 text-brand-700`** (or a brand-700 bottom border for tabs, left border for list rows).
   "On" segmented/filter choices go solid: `bg-brand-700 text-white`.
8. **Every list has an empty state** in plain, slightly human language, `text-slate-400` ("Nothing waiting on triage.").
9. **Mobile-first and native-aware.** Works at 375px, tables scroll (`overflow-x-auto`), multi-pane layouts
   collapse below `md`, every page calls `native_navbar_tag("Title")`, and the web nav hides when `native_app?`.
10. **Shared class strings and color rules live in helpers** (`ui_helper.rb`). One method decides what color a
    status is; every view calls it.
11. **Full-width pages.** Never wrap a page in `max-w-*xl`. Use `px-4 sm:px-6` gutters and grid columns when
    content gets wide. The only narrow pages are sign-in and 2–4 field forms (`max-w-sm`/`max-w-md mx-auto`).
    Width caps *inside* a page are fine (dropdowns, rails, `max-w-[42ch]` on a paragraph, the 560px email).
12. **Respect reduced motion.** Every animation has a `motion-reduce:` fallback that shows the final state.
13. **Shell first; story surfaces stay out of the app.** No giant numerals, dark slides, textures, glows, or scroll
    animations on working screens. A story page may link into the app; app pages don't borrow from story pages.

## Palette

```
brand-50  #f0f7f1  selected tint, story "mint" slide, email tiles
brand-100 #dcebe0
brand-200 #b9d7c2  muted bars on light cards
brand-300 #8fbd9c  secondary bars on dark
brand-600 #2f7a3e  focus ring, progress/chart bars, checkbox accent
brand-700 #1f4d2b  PRIMARY: buttons, avatars, active text, links, native tint, "forest" slide
brand-800 #173a24  primary hover
brand-900 #0f2818  text on lime, darkest brand, "dark" slide, theme-color

lime-50   #fbfce8  callout background
lime-100  #f3f6c6  "special" badge bg
lime-300  #dbe36a  accent text on brand-700
lime-400  #c3d117  CTA, highlight bar, accent text on brand-900, "lime" slide
lime-500  #aebe14  CTA hover, callout border
lime-600  #8a9710
lime-700  #6d7a0d  text on lime-100

Neutrals: slate. 900 headings, 700 body/labels, 500 secondary, 400 meta/empty, 300 disabled,
200 borders, 100 dividers/badge bg, 50 canvas/hover.
Danger: rose (rose-600 solid, rose-50/rose-700 soft). Warning: amber-50/amber-700.
Flash: green-50/green-700 (notice), red-50/red-700 (alert).
On dark: white at /80 body, /70 secondary, /60 meta, /50 eyebrows, /40 fine print; /10 rings, /5 panels.
```

## Workflow and review

1. Pick the closest [page pattern](#page-patterns). Don't invent a layout. Reach for a [story pattern](#story-surfaces-secondary)
   only if the page is one of the secondary surfaces listed there.
2. Build from [Components](#components), copying class strings exactly. Used three or more times → helper.
3. Write copy per [Voice](#voice-copy-and-formatting).
4. Set `content_for :title, "<Page> | <App name>"` and `native_navbar_tag("<Page>")`.
5. Check 375px, 768px, 1280px; empty, one-item, and many-item states; reduced motion.

Before calling it done:

- [ ] No raw hex in classes except data-driven colors; no `text-sm`/`text-base` drift in the shell
- [ ] At most one lime CTA visible
- [ ] Inputs use `form_field_class`, labels `form_label_class`; focus is visible (`focus:ring-2 focus:ring-brand-600/20`)
- [ ] Icon-only buttons have `aria-label`; decorative SVGs and glows have `aria-hidden="true"`
- [ ] Destructive actions use `data: { turbo_confirm: "…?" }` and are understated
- [ ] Empty state present; tables in `overflow-x-auto`; multi-pane collapses below `md`
- [ ] No `max-w-*xl` page wrapper
- [ ] JS is Stimulus, with a header comment explaining *why*
- [ ] Animations have `motion-reduce:` fallbacks; numbers are correct server-side without JS

---

## Starting a new app

```bash
rails new <app_name> --database=postgresql --css=tailwind --javascript=importmap
cd <app_name>
bin/rails generate authentication          # Rails 8 built-in auth
```

Add as needed: `ruby_native` (mobile shell), `letter_opener` (dev), `rspec-rails`, `factory_bot_rails`, `faker`.

Copy the [templates](#templates):

| Template | Destination |
|---|---|
| `application.css` | `app/assets/tailwind/application.css` (replace) |
| `application.html.erb` | `app/views/layouts/application.html.erb` (replace) |
| `_nav.html.erb` | `app/views/layouts/_nav.html.erb` |
| `mailer.html.erb` | `app/views/layouts/mailer.html.erb` (replace) |
| `ui_helper.rb` | `app/helpers/ui_helper.rb` |
| `controllers/*.js` | `app/javascript/controllers/` (skip `story` and `count_up` unless the app has story surfaces) |
| `ruby_native.yml` | `config/ruby_native.yml` (only if shipping native) |
| `styleguide/textures/*.svg` | `app/assets/images/textures/` (only if the app has story surfaces) |

**Logos.** Light surfaces use the color logo (`811 Icon - Right.jpg` in `usan_events`, `usanorthlogo.png` in
`usan-wrapped`): 64px mobile / 100px desktop in the header. Dark surfaces use `usanorthlogo-white.png` (w-24 to w-36).

Then replace `APP_NAME` (full name, in titles), `APP_SHORT_NAME` (sentence case, under the logo and in email),
and `NAV_ITEMS` (3–6 sections, most-used first; it's also the logo link target).

Conventions to carry over:

- `Current.user` provides `initials`, `short_name`, `job_title` for the header menu. Multi-tenant apps show
  `Current.account.name` under the short name and a "Switch account" menu group.
- Secrets come from **Hatchbox env vars** in production, not `credentials.yml.enc`.
- Data→color logic (status colors, per-person colors) is **one helper method**.
- Stimulus controllers open with a comment on *why* they exist. Comments explain reasons, not mechanics.
- Admin areas get their own `layouts/admin.html.erb`: same header shape, `<meta name="robots" content="noindex">`,
  short name "<App> admin".

---

## Components

Class strings come from production views unless marked *Illustrative*, which means the example follows the system but hasn't shipped in an app yet; check it in the browser before relying on it. Prefer the `ui_helper.rb` helpers (`btn_class(:cta)`,
`form_field_class`, `form_label_class`, `control_input_class` with `switch_track` / `checkbox_box`, `tag_pill`, `level_badge`, `stat_tile`, `eyebrow`,
`flash_messages`, `nav_link_to`); the raw strings show what they produce.

### Buttons

| Role | `btn_class` | Classes |
|---|---|---|
| **CTA (lime)**, one per screen | `:cta` | `flex items-center justify-center gap-1.5 bg-lime-400 hover:bg-lime-500 text-brand-900 text-[13px] font-semibold px-3.5 py-2 rounded-md shadow-sm shadow-lime-400/30 cursor-pointer border-0` |
| **Primary**: submit, save | `:primary` | `bg-brand-700 hover:bg-brand-800 text-white text-[13px] font-semibold px-4 py-2.5 rounded-md cursor-pointer border-0` |
| **Secondary** (outlined) | `:secondary` | `text-[12px] font-medium text-brand-700 hover:text-brand-800 border border-slate-200 rounded-md px-2.5 py-1.5 bg-white cursor-pointer` |
| **Text action** | `:text` | `text-[12px] font-medium text-brand-700 hover:text-brand-800 bg-transparent border-0 cursor-pointer` |
| **Quiet / cancel / sign out** | `:quiet` | `text-[13px] font-medium text-slate-500 hover:text-slate-700 bg-transparent border-0 cursor-pointer` |
| **Destructive** | `:danger` | `text-[12px] text-slate-400 hover:text-rose-600 bg-transparent border-0 cursor-pointer` + `turbo_confirm` |
| **Emergency** | `:emergency` | `bg-rose-600 hover:bg-rose-700 text-white text-[13px] font-semibold px-4 py-2.5 rounded-md`. Only for reporting a hit line (damage reports); never a second CTA. |
| **Icon square** | | `w-8 h-8 flex items-center justify-center rounded-md border border-slate-200 text-slate-500 hover:bg-slate-50` + `aria-label` |

- Full-width submit: prepend `w-full`. Big hero submit: `w-full #{btn_class(:cta)} py-3 text-[14px]`.
- `button_to` renders a `<button>`: always include `border-0 cursor-pointer`.
- Slow submits get `data: { turbo_submits_with: "Sending..." }`.
- CTA icons: `plus_icon` for "New …", a right arrow (`M5 12h14M13 6l6 6-6 6`) for "go" actions.

### Form fields

```erb
<div>
  <%= f.label :title, class: form_label_class %>
  <%= f.text_field :title, class: form_field_class, placeholder: "Sac Valley Ag Field Day" %>
  <p class="mt-1.5 text-[12px] text-slate-500">One line on what this field is for.</p>
</div>
```

- Same `form_field_class` for `select`, `number_field`, `datetime_field`, `email_field`.
- Two-up: `grid grid-cols-1 sm:grid-cols-2 gap-4`.
- Switch (one setting, on or off) and checkbox (pick several from a list) are drawn, not native. Inside
  `<label class="flex items-center gap-2 text-[13px] text-slate-700 cursor-pointer">`, give the input
  `control_input_class` (add `role: "switch"` for a switch), then follow it with `switch_track` or `checkbox_box`.
- Range slider: `w-full accent-brand-700`.
- Readonly / not-yet-filled: inline `background-color:#f8fafc; color:#94a3b8;`.
- **Search input with icon:**

```erb
<div class="relative">
  <svg class="absolute left-3 top-1/2 -translate-y-1/2 text-slate-400" width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" aria-hidden="true"><circle cx="11" cy="11" r="7"/><path d="M21 21l-4.3-4.3"/></svg>
  <%= f.text_field :q, value: params[:q], placeholder: "Search events, cities, requesters...",
        data: { action: "input->auto-submit#debouncedSubmit" },
        class: "w-full pl-9 pr-3 py-2 text-[13px] rounded-md border border-slate-200 bg-slate-50 focus:bg-white focus:outline-none focus:ring-2 focus:ring-brand-600/20 focus:border-brand-600 placeholder:text-slate-400" %>
</div>
```

Filter forms auto-submit through the `auto-submit` controller and target a Turbo Frame, so there's no submit button.

**Radio choices as buttons (no JS).** Use `has-[:checked]` on the label and an `sr-only` radio:

```erb
<fieldset>
  <legend class="<%= form_label_class %>">Ticket system</legend>
  <div class="grid grid-cols-2 gap-2">
    <% options.each do |value, label| %>
      <label class="flex items-center justify-center gap-2 px-3 py-2.5 rounded-md border border-slate-200 text-[13px] font-medium text-slate-600 cursor-pointer hover:bg-slate-50 has-[:checked]:bg-brand-700 has-[:checked]:border-brand-700 has-[:checked]:text-white has-[:focus-visible]:ring-2 has-[:focus-visible]:ring-brand-600/30">
        <%= f.radio_button :context, value, class: "sr-only" %>
        <%= label %>
      </label>
    <% end %>
  </div>
</fieldset>
```

For pill-shaped choices (years, categories) swap the label to `px-3.5 py-1.5 rounded-full bg-slate-100 text-slate-600 hover:bg-slate-200 has-[:checked]:bg-brand-700 has-[:checked]:text-white`.

### Form sections

```erb
<section class="space-y-4">
  <%= eyebrow "Schedule" %>
  …fields…
</section>

<div class="flex items-center justify-end gap-3 pt-2 border-t border-slate-100">
  <%= link_to "Cancel", back_path, class: btn_class(:quiet) %>
  <%= f.submit "Save", class: btn_class(:primary) %>
</div>
```

Stack sections with `space-y-8` (`space-y-10` on settings). Help under an eyebrow: `text-[12px] text-slate-400 -mt-2`.

### Filter pills and segmented ranges

```erb
<%# pill, rounded-full, for category filters %>
<label class="px-2.5 py-1 rounded-full text-[12px] font-medium cursor-pointer <%= active ? 'bg-brand-700 text-white' : 'bg-slate-100 text-slate-600 hover:bg-slate-200' %>">
  <%= f.radio_button :type, value, checked: active, class: "hidden", data: { action: "change->auto-submit#submit" } %>
  <%= label %>
</label>

<%# segmented link, rounded-md, for time ranges %>
<%= link_to label, path, class: "px-3 py-1.5 text-[12px] font-medium rounded-md #{active ? 'bg-brand-700 text-white' : 'bg-white border border-slate-200 text-slate-600 hover:bg-slate-50'}" %>
```

The current item in link-based switchers is a `<span aria-current="page">`, not a link.

### Badges and tags

| Kind | Classes |
|---|---|
| Neutral tag | `text-[11px] font-medium text-slate-500 bg-slate-100 px-1.5 py-0.5 rounded` |
| Highlight tag | `text-[11px] font-medium text-lime-700 bg-lime-100 px-1.5 py-0.5 rounded` |
| Warning tag | `text-[11px] font-medium text-rose-700 bg-rose-50 px-1.5 py-0.5 rounded` |
| Skill chip | `text-[10px] font-medium text-slate-500 bg-slate-100 px-1.5 py-0.5 rounded uppercase tracking-wide` |
| Level badge | `text-[10px] font-semibold px-1.5 py-0.5 rounded` + `high: bg-rose-600 text-white`, `watch: bg-lime-400 text-brand-900`, `ok: bg-white text-slate-500 border border-slate-200`, `low: …text-slate-400…` |

Lifecycle statuses (pending → sent → delivered / errored) map to slate → lime → brand → rose:
`text-slate-600 bg-slate-100`, `text-lime-700 bg-lime-100`, `text-brand-700 bg-brand-50`, `text-rose-700 bg-rose-50`.
Put the *why* (flag reasons, error message) in a `title:` tooltip.

### Status dots and avatars

- **Dot:** `w-2 h-2 rounded-full flex-none` with `style="background: <%= color %>"`.
- **Avatar:** `w-8 h-8 rounded-full bg-brand-700 text-white text-[12px] font-semibold flex items-center justify-center flex-none` with initials.
  Per-record color: same shape with an inline `background`. Sizes `w-9` rows, `w-14 text-[16px]` profile header.
- Records on maps or calendars get a **stored color**, used everywhere they appear (dot, avatar, bar, chart, row border via `--row-color`).

### Cards, surfaces, stat tiles

- **Card:** `bg-white border border-slate-200 rounded-lg p-3` (or `p-4`)
- **List card:** add `divide-y divide-slate-100`; rows `flex items-center justify-between px-4 py-2.5 hover:bg-slate-50`
- **Inset tile:** `bg-slate-50 rounded-lg p-3`
- **Section heading above a card:** `<h2 class="text-[13px] font-semibold text-slate-900 mb-3">Per-liaison breakdown</h2>`

**Stat tiles (KPI row)** — `stat_tile(label, value)` renders one:

```erb
<div class="grid grid-cols-2 sm:grid-cols-3 lg:grid-cols-5 gap-3 mb-8">
  <div class="border border-slate-200 rounded-lg p-3 bg-white">
    <p class="text-[11px] text-slate-400">Open requests</p>
    <p class="text-[20px] font-semibold text-slate-900"><%= @report.open_requests_count %></p>
  </div>
</div>
```

Use `text-[18px]` on profile pages and `text-[15px]` when the tile holds an editable input. Ratios inline: `3 / 5`.

**Key/value grid (detail panels)** — a hairline grid from `gap-px` on a slate background:

```erb
<div class="grid grid-cols-2 gap-px bg-slate-100">
  <div class="bg-white p-3">
    <p class="text-[11px] text-slate-400">Date</p>
    <p class="text-[13px] font-medium text-slate-800">Tue, Oct 14</p>
  </div>
</div>
```

### Tables

```erb
<div class="border border-slate-200 rounded-lg overflow-hidden overflow-x-auto bg-white">
  <table class="w-full text-[13px]">
    <thead>
      <tr class="border-b border-slate-100 text-left text-[11px] uppercase tracking-wide text-slate-400">
        <th class="px-3 py-2">Event</th>
        <th class="px-3 py-2 text-right">Miles</th>
      </tr>
    </thead>
    <tbody class="divide-y divide-slate-100">
      <tr class="hover:bg-slate-50">
        <td class="px-3 py-2.5">
          <%= link_to event.title, event_path(event), class: "font-medium text-slate-900 hover:text-brand-700" %>
          <p class="text-[11px] text-slate-500">Outreach | Woodland</p>
        </td>
        <td class="px-3 py-2.5 text-right tabular-nums">1,204</td>
      </tr>
      <% if rows.none? %>
        <tr><td colspan="2" class="px-3 py-6 text-center text-slate-400">Nothing waiting on triage.</td></tr>
      <% end %>
    </tbody>
  </table>
</div>
```

- Numbers right-aligned and `tabular-nums`; dates and durations `whitespace-nowrap`.
- Row actions in the last column: `flex items-center justify-end gap-2`.
- Inline progress bar: `w-20 h-1.5 bg-slate-100 rounded-full overflow-hidden` > `h-full bg-brand-600` at `style="width: N%"`.
- **Bulk select:** the `selection` controller gives a select-all box (with `indeterminate`), a live count, and
  disables action buttons at zero.

### Alerts and callouts

```erb
<%# flash (flash_messages renders these) %>
<p class="py-2 px-3 bg-red-50 mb-5 text-red-700 text-[13px] font-medium rounded-md" id="alert"><%= alert %></p>
<p class="py-2 px-3 bg-green-50 mb-5 text-green-700 text-[13px] font-medium rounded-md" id="notice"><%= notice %></p>

<%# inline warning %>
<p class="text-[12px] text-amber-700 bg-amber-50 rounded-md px-2.5 py-1.5">This event needs a second liaison.</p>

<%# brand callout (state the user should know about) %>
<div class="rounded-lg bg-lime-50 border-l-2 border-lime-500 px-4 py-3 text-[13px] text-brand-900">Load hold active. …</div>
```

**Confirmation state** — after a form sends something (an email, an invite), replace the form with (*illustrative: the pattern is from USAN Wrapped, this generic version isn't*):

```erb
<div class="text-center py-4">
  <div class="mx-auto mb-5 flex size-14 items-center justify-center rounded-full bg-lime-100 text-brand-700">
    <svg width="26" height="26" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect x="2" y="4" width="20" height="16" rx="2"/><path d="m22 7-10 6L2 7"/></svg>
  </div>
  <h2 class="text-xl font-semibold text-slate-900">Check your inbox</h2>
  <p id="notice" class="mt-2 text-[13px] text-slate-500 leading-relaxed"><%= notice %></p>
  <p class="mt-4 text-[12px] text-slate-400">Nothing after a few minutes? Check spam.</p>
  <%= link_to "Send to a different address", root_path, class: "inline-block mt-6 #{btn_class(:text)}" %>
</div>
```

### Colored header band (detail panel)

Detail panels open with a solid status-colored header:

```erb
<div class="<%= status_bg_class(record) %> px-5 py-4 text-white">
  <div class="flex items-center justify-between">
    <div class="flex items-center gap-2 text-[11px] font-medium uppercase tracking-wide text-white/70">
      <span><%= record.status %></span><span>|</span><span><%= record.reference_code %></span>
    </div>
    <div class="flex items-center gap-3">
      <%= link_to "Edit", edit_path, class: "text-white/70 hover:text-white text-[12px] font-medium" %>
      <%= link_to close_path, class: "text-white/70 hover:text-white text-lg leading-none", aria: { label: "Close" } do %>&times;<% end %>
    </div>
  </div>
  <p class="text-lg font-semibold mt-1"><%= record.title %></p>
  <p class="text-[13px] text-white/80"><%= record.subtitle %></p>
</div>
```

After the band, stack sections as `<div class="p-4 border-b border-slate-100">`, each starting with
`<%= eyebrow "Requester", tag: :p, class: "mb-2" %>`.

### Sidebar list rows

```erb
<%= link_to path, data: { turbo_frame: "detail" }, style: "--row-color: #{color}",
      class: class_names("sidebar-row block px-4 py-3 border-l-2 border-transparent hover:bg-slate-50", "is-active" => selected) do %>
  <div class="flex items-center justify-between gap-2">
    <p class="text-[13px] font-medium text-slate-900 truncate">Title</p>
    <p class="text-[11px] text-slate-400 flex-none">Tue, Oct 14</p>
  </div>
  <p class="text-[12px] text-slate-500 mt-0.5">City | 09:00–12:00 | 42m drive</p>
<% end %>
```

Sticky group headers: `px-4 pt-4 pb-1 flex items-center gap-2 sticky top-0 bg-white` with a dot, eyebrow, and count.

### Dropdown menu

Use the `dropdown` controller.

```erb
<div class="relative" data-controller="dropdown">
  <button type="button" data-action="click->dropdown#toggle" class="… cursor-pointer border-0 bg-transparent">…</button>
  <div data-dropdown-target="panel" class="hidden absolute right-0 top-full mt-1 w-52 bg-white border border-slate-200 rounded-md shadow-lg py-1 z-20">
    <%= link_to "Account settings", path, class: "block px-3 py-2 text-[13px] text-slate-700 hover:bg-slate-50" %>
    <div class="border-t border-slate-100 mt-1 pt-1">
      <p class="px-3 py-1 text-[11px] font-semibold uppercase tracking-wide text-slate-400">Group label</p>
      …
    </div>
  </div>
</div>
```

### Empty states

- **In a list or table:** a single `text-[13px] text-slate-400` line (table: `px-3 py-6 text-center`).
- **Whole panel or page:** centered icon and sentence, inside the normal shell:

```erb
<div class="h-full flex flex-col items-center justify-center text-center px-6 text-slate-400">
  <svg width="32" height="32" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.5" class="mb-3" aria-hidden="true">…</svg>
  <p class="text-[13px]">Select an event from the sidebar or map to see its details.</p>
</div>
```

### Charts

App charts use Chart.js through the `bar-chart` controller (*illustrative wrapper markup; the controller and chart settings are production*):

```erb
<div class="bg-white border border-slate-200 rounded-lg p-3" style="height: 200px;">
  <canvas data-controller="bar-chart"
          data-bar-chart-labels-value="<%= labels.to_json %>"
          data-bar-chart-values-value="<%= values.to_json %>"
          aria-label="Events per week: <%= labels.zip(values).map { _1.join(" ") }.join(", ") %>" role="img"></canvas>
</div>
```

- Bars `#2f7a3e` (brand-600), over-limit bars `#dc2626`, `borderRadius: 4`, `maxBarThickness: 28`.
- No legend, no x gridlines, y starts at 0 with integer ticks.
- Story surfaces and email use plain HTML bars instead (see [CSS bar chart](#css-bar-chart)).

### Icons

Inline SVG, `viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-linecap="round"`, `aria-hidden="true"`.
Stroke 2 normally, 2.5–3 for small bold glyphs (plus, check, chevron), 1.5 for large empty-state icons.
Sizes 14–16px in controls, 20px hamburger, 26px confirmation circle, 32px empty states. Paths from Lucide.

---

## Page patterns

Every working screen is one of these. Every page starts with:

```erb
<% content_for :title, "Requests | USAN Event Liaison Tracker" %>
<%= native_navbar_tag("Requests") %>
```

### 1. Index / table

```erb
<div class="px-4 sm:px-6 py-6 sm:py-8">
  <div class="flex flex-col sm:flex-row sm:items-center sm:justify-between gap-3 mb-6">
    <div>
      <h1 class="text-xl font-semibold text-slate-900">Incoming requests</h1>
      <p class="text-[13px] text-slate-500 mt-1"><%= pluralize(@requests.size, "event") %> awaiting assignment</p>
    </div>
    <%# lime CTA %>
  </div>
  <%# table %>
</div>
```

The subtitle is a live count or context sentence, never marketing copy.

### 2. Dashboard

```
H1 + segmented range links (right)
context line (text-[13px] text-slate-500 mb-6): "48-week calendar | 3 events per liaison per week"
KPI row: grid-cols-2 sm:grid-cols-3 lg:grid-cols-5 gap-3 mb-8
Main row: grid-cols-1 lg:grid-cols-3 gap-6 mb-8
  ├─ lg:col-span-2 → h2 + table
  └─ 1 col         → h2 + watch-list card
Charts row: grid-cols-1 sm:grid-cols-2 gap-6 mb-8 (200px chart cards)
Upcoming: h2 + list card
```

Section titles are `text-[13px] font-semibold text-slate-900 mb-3`. Queries live in a PORO (`DashboardReport`); the view only renders.

### 3. Master / detail

```erb
<div class="flex flex-col md:flex-row" style="height: calc(100vh - var(--app-header-height));">
  <aside class="hidden md:flex flex-col w-full md:w-[300px] md:flex-none border-r border-slate-200 bg-white">
    <%= render "things/sidebar" %>   <%# filter form (p-4 border-b border-slate-100) + list (flex-1 overflow-y-auto) %>
  </aside>
  <main class="flex-1 min-w-0 overflow-y-auto">
    <%= turbo_frame_tag "thing_detail" do %> … <% end %>
  </main>
</div>
```

- Sidebars `300px` (people) / `340px` (events); optional third rail `380px` with `border-l`.
- `--app-header-height` is set on `<body>` (64px web, 0px native). Use it for every full-height layout.
- **A panel beside a map is resizable.** Put `resizable_pane_data("layout-name")` on the element holding both, give the
  panel `MapsHelper::RESIZABLE_PANE_CLASS` plus its default (`[--pane-default:380px] xl:[--pane-default:440px]`) and
  `data-resizable-pane-target="pane"`, and render `pane_resize_handle` straight after it. For a list beside a map card
  in a padded page use `MapsHelper::RESIZABLE_GRID_CLASS` and `pane_resize_handle placement: :gap` inside the first
  column. The panel never goes under 280px and the map never under 320px; the width is remembered per layout name.
- Rows target the detail frame; the filter form targets the sidebar's own frame so the detail survives searching.
  Actions that change list membership use `turbo_frame: "_top"`.
- Mobile: separate pages with a back link, `mobile-tabs`, or `bottom-sheet` (see [Mobile](#mobile-native-and-email)).

Mobile back link on show pages:

```erb
<%= link_to things_path, class: "md:hidden flex items-center gap-1.5 px-4 pt-4 text-[13px] font-medium text-brand-700 hover:text-brand-800" do %>
  <svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.5" stroke-linecap="round" aria-hidden="true"><path d="M15 18l-6-6 6-6"/></svg>
  All things
<% end %>
```

### 4. Profile / record show

```
<div class="p-4 sm:p-6">
  optional lime callout
  header: avatar w-14 + h1 text-lg + meta line + chips | right: text-2xl number + badge + Edit/Delete text actions
  stat tiles grid-cols-2 sm:grid-cols-4 gap-3 mb-8 (text-[18px])
  sections: h2 text-[13px] font-semibold + card/table/chart
```

### 5. Form page

```erb
<div class="px-4 sm:px-6 py-6 sm:py-10">
  <h1 class="text-xl font-semibold text-slate-900">New event request</h1>
  <p class="text-[13px] text-slate-500 mt-1 mb-8">One sentence on what happens after submit.</p>
  <%= form_with model: @thing, class: "space-y-8" do |f| %>
    <%= render "form_errors", object: @thing %>
    <section class="space-y-4">…</section>
    <div class="flex items-center justify-end gap-3 pt-2 border-t border-slate-100">…</div>
  <% end %>
</div>
```

Full width: pair short fields two-up, go three/four-up at `lg`, or put sections side by side (`lg:grid-cols-2 gap-8`).
Fields live in a `_form_fields` partial shared by new, edit, and inline edit. Errors use the red flash style with
`full_messages` in `text-[12px]`.

### 6. Auth and small forms

The only width-capped page. No nav.

```erb
<div class="max-w-sm mx-auto px-6 py-10 sm:py-16">
  <h1 class="text-xl font-semibold text-slate-900 mb-1">Sign in</h1>
  <p class="text-[13px] text-slate-500 mb-6">Welcome back.</p>
  <%= flash_messages %>
  <%= form_with url: session_path, class: "space-y-4" do |f| %> … full-width primary submit … <% end %>
  <%= link_to "Forgot password?", new_password_path, class: "block text-center text-[12px] text-slate-500 hover:text-slate-700 mt-4" %>
</div>
```

Use this for every staff sign-in. Only a customer-facing sign-in that lives on a marketing page may use the
story [split hero](#landing-and-sign-in-hero) instead.

### Calendar grid

7-column grid (`min-w-[700px]` in `overflow-x-auto`), cells `p-1.5 border-b border-r border-slate-100` at
`min-height: 96px`, out-of-month cells `bg-slate-50/60` with `text-slate-300` dates, event bars
`text-[10px] px-1.5 py-0.5 rounded truncate` colored by the shared color helper. Max 3 per cell, then "+N more".

### Long-form reference page (methodology, help)

A normal page header (`h1` + one-line subtitle), then `px-4 sm:px-6 py-6 sm:py-8 lg:grid lg:grid-cols-12 lg:gap-16`.
(A public page may swap the header for the story [dark header](#story-chrome).)

- **Sticky TOC** `hidden lg:block lg:col-span-3` > `sticky top-8`: eyebrow "On this page", then an
  `ol.space-y-1.5.border-l.border-slate-200.text-[13px]` of links `-ml-px block border-l-2 border-transparent pl-4 text-slate-500 hover:border-brand-600 hover:text-slate-900`.
- **Article** `lg:col-span-8 max-w-[68ch] text-[15px] leading-relaxed text-slate-700`, with prose styled by arbitrary
  child selectors on the article (`[&_h2]:text-2xl [&_h2]:font-bold`, `[&_section+section]:border-t …`) so the copy stays plain HTML.
  No typography plugin.

---

## Voice, copy, and formatting

USAN apps are tools for colleagues and customers. Write like a competent coworker: plain, brief, a little warm, never cute.

- **Sentence case everywhere** (buttons, headings, nav). Uppercase only via CSS on eyebrows and badges.
- **Headings describe the job:** "Liaison load & balance", "Incoming requests", "Burnout watch".
- **Buttons are verbs** that say what happens: "Auto-assign", "Save & re-score queue", "Email my wrapped", "Download image".
- **Subtitles carry live context:** "12 events awaiting assignment", "48-week calendar | 3 events per liaison per week".
- **Empty states are human sentences ending in a period:** "Nothing waiting on triage." "Nobody's flagged right now."
- **Explanations sit next to the control** in `text-[12px] text-slate-500` ("The login you use to file tickets with USAN.").
- **Confirmations are questions naming the consequence:** "Delete Jane Doe? This removes their login too."
- **Disabled actions explain themselves** in a `title`.
- **Story headlines state the finding as a sentence**, address the reader as "you", and thank them where it's earned
  ("A damage-free year." "Thank you for working safely."). Every stat gets a one-line definition somewhere, and a
  "How these numbers are calculated" link.
- **Examples are labeled as examples.**
- **Avoid** exclamation points, "Oops", "Successfully", emoji, and Title Case.

**Punctuation:** `|` with spaces between inline facts (`Woodland | 09:00–12:00 | 42m drive`); `&ndash;` for ranges;
`&mdash;` for a missing value in tables (or "Not yet calculated" in panels); `&times;` for close and multipliers;
`&amp;` in headings.

| Data | Format | Ruby |
|---|---|---|
| Short date | `Tue, Oct 14` | `strftime("%a, %b %-d")` |
| No weekday | `Oct 14` | `strftime("%b %-d")` |
| Full date | `Oct 14, 2026` | `strftime("%b %-d, %Y")` |
| Long date (email, story) | `Tuesday, October 14` (+ `, 2026` when the year isn't obvious) | `strftime("%A, %B %-d")` |
| Log timestamp | `Oct 14, 09:00` | `strftime("%b %-d, %H:%M")` |
| Time / hour | 24-hour `09:00` | `strftime("%H:%M")`, `format("%02d:00", hour)` |
| Relative | `3 hours ago` | `"#{time_ago_in_words(t)} ago"` |
| Duration | `3h 15m` / `52m` | `format_minutes` |
| Distance | `42mi` | `"#{n}mi"` |
| Week | `W42` | `strftime("W%V")` |
| Ratio | `3 / 5` tile, `3/5` table | |
| Numbers | `1,204` | `number_with_delimiter` |
| Big numbers (story) | `191k`, `1.25m`, `4.2M sq ft` | short-number helper / `number_to_human` |
| Rank | `01`–`05` | `format("%02d", n)` |
| Counts | `12 events` | `pluralize` |
| Person, compact | "Jane" | `name.split.first` |

Page titles: `"<Page> | <App full name>"`; records use the record name (`"#{@liaison.name} | USAN Event Liaison Tracker"`).

---

## Mobile, native, and email

### Responsive rules

- **`md` (768px) is the mobile/desktop switch.** `sm` for small tweaks, `lg` for dashboard columns and story 12-col grids.
- Gutters `px-4 sm:px-6` (story pages `lg:px-16`). Vertical `py-6 sm:py-8`. Full-height story sections use `min-h-dvh`.
- **Nav:** desktop links `hidden md:flex`; below `md` a hamburger toggles a stacked panel (same `dropdown` controller);
  the lime CTA moves into it below `sm`.
- **Tables never reflow into cards.** They scroll in `overflow-x-auto`.
- **Multi-pane below `md`:** separate pages with a back link, **tabs** (`mobile-tabs`: `flex-1 py-3 text-center border-b-2`,
  active `border-brand-700 text-brand-700`), or a **bottom sheet** (`bottom-sheet`: snap 14% / 50% / 88%, `rounded-t-2xl`,
  `shadow-[0_-8px_24px_rgba(15,23,42,0.15)]`, handle `w-10 h-1.5 rounded-full bg-slate-300`, a static 380px rail at `md+`).
- **Story layouts** reorder on phones so the visual comes first (`order-1 lg:order-2`), giant numerals use `vw` sizes,
  and decorative extras (example-card fans) hide below `sm`.
- Mobile-only controllers no-op on desktop (`matchMedia("(min-width: 768px)")`) and say so in their header comment.

### Native app (Ruby Native gem)

- Head: `<%= stylesheet_link_tag :ruby_native %>`, viewport with `viewport-fit=cover`.
- `<body class="native-inset …" style="--app-header-height: <%= native_app? ? "0px" : "64px" %>;">`
- Web nav only `unless native_app?`, then `<%= native_tabs_tag %>`. Every page calls `native_navbar_tag("Title")`.
- `config/ruby_native.yml`: `mode: advanced`, tint `#1f4d2b`, white backgrounds, navbar foreground `#0f2818`, dark
  status bar, tabs mirroring the web nav (max 5, SF Symbols). Settings and admin stay web-only.
- Public story apps without a native shell set `<meta name="theme-color" content="#0f2818">` instead.

### Email (ActionMailer)

All styles inline, same palette as hex. Use the mailer layout [template](#templates).

- Canvas `#f8fafc`, 560px max, 32px/16px padding. Header band `#1f4d2b` with the 100px logo and app name in
  `rgba(255,255,255,0.7)` 13px. Body card white, `1px solid #e2e8f0`, text `#1e293b` 14px/1.6. Footer `#94a3b8` 11px:
  "<Account name> | This is an automated message."
- Key/value table: label `#64748b` 130px, value `#1e293b` 600. Eyebrow `#64748b` 12px uppercase, 0.05em.
- Button: `background:#1f4d2b; color:#fff; padding:10px 20px; border-radius:6px; font-weight:600; font-size:13px; text-decoration:none`,
  wrapped in a `role="presentation"` table cell with the same background. Follow with a plain-text "Button not working? Paste this…" URL.
- **Recap emails** mirror the story: a `#0f2818` hero table (radius 12px) with a monospace `#c3d117` kicker, a 64px
  weight-800 lime number, white label, and **month bars built from table cells** (`#2f7a3e`, peak `#c3d117`,
  heights in px; no flex or grid in email); then two-by-two highlight tiles (`#f0f7f1`, radius 10px, `#1f4d2b` uppercase
  label, 20px/800 `#0f2818` value, `#64748b` detail).
- Set a `:preheader` with the headline numbers. Greeting uses the first name ("Hi Jane,"). Always ship a `.text.erb` part.
- Dev uses `letter_opener`.

---

## Story surfaces (secondary)

A secondary, opt-in layer from USAN Wrapped for pages that need more design than the shell gives. Everything above
still applies (tokens, buttons, voice, one lime CTA); this adds big type, color-blocked sections, texture, and motion.

**Use story surfaces only for:**

- **Presentation dashboards**: overview pages people look at rather than work in (leadership summaries, public
  stats, an annual report page). The working dashboard in the app, the one with tables and actions, stays
  [shell pattern 2](#2-dashboard).
- **Marketing and landing pages**, including a customer-facing sign-in that lives on one.
- **Recaps and celebrations**: year-in-review stories, milestones.
- **Share images and their emails.**

**Never for** indexes, forms, detail panels, settings, admin, operational dashboards, or empty and error states inside
the app. Those always use the shell, even when the app also has story pages.

Within a story page, keep the volume proportional: a presentation dashboard usually needs only the type scale, light
panels, the [CSS bar chart](#css-bar-chart) and [ranked list](#ranked-list), and maybe `count_up`. Full-screen
slides, textures, glows, and scroll-snapping are for recaps and landing heroes.

The helpers named here (`slide_tag`, `kicker`, `reveal`, `count_up`, `hour_dial`, `_ranked_list`, `_centered_card`)
live in `usan-wrapped`'s `WrappedHelper` and `app/views/accounts/`. Port only the ones you use.

### Story type scale

| Use | Classes |
|---|---|
| Hero headline | `text-5xl sm:text-6xl xl:text-7xl font-extrabold tracking-tight text-balance leading-[1.02]` |
| Slide headline | `text-4xl sm:text-5xl lg:text-6xl font-extrabold tracking-tight text-balance` (+ `max-w-[16ch]`–`[20ch]`) |
| Statement headline | `text-5xl sm:text-7xl lg:text-8xl font-extrabold tracking-tight text-balance` |
| Giant numeral | `text-[30vw] sm:text-[24vw] lg:text-[min(18vw,19rem)] font-extrabold leading-[0.85] tracking-tighter` + `-ml-1 sm:-ml-2` optical nudge |
| Big stat | `text-4xl`–`text-7xl font-extrabold tracking-tight(er) tabular-nums` |
| Lead paragraph | `text-lg text-slate-600 max-w-[40ch]` (on dark `text-white/70`) |
| Kicker | `font-mono text-xs uppercase tracking-widest` (`kicker(text, theme:)`) |
| Card eyebrow | `text-[11px] font-semibold uppercase tracking-wide` |

Headlines are full sentences that *say the finding* ("July was your busiest month."), with the key word or number
in `text-lime-400` (dark) or `text-brand-700` (light). Every number gets `tabular-nums`.

### Slide themes

Five themes, one per slide, alternating so no two neighbors match. `slide_tag(name, theme:, label:)` renders a
full-height `section` (`relative min-h-dvh snap-start overflow-hidden flex flex-col justify-center px-6 sm:px-10 lg:px-16 pt-24 pb-16`):

| Theme | Surface | Kicker tone | Use for |
|---|---|---|---|
| `dark` | `bg-brand-900 text-white` | `text-lime-400` | intro, places, timelines |
| `forest` | `bg-brand-700 text-white` | `text-lime-300` | a single big moment (busiest day, dig area) |
| `lime` | `bg-lime-400 text-brand-900` | `text-brand-900/70` | the headline number, good news |
| `light` | `bg-white text-slate-900` | `text-brand-700` | charts, ranked lists, summary |
| `mint` | `bg-brand-50 text-brand-900` | `text-brand-700` | habits, secondary stats |

Each theme also sets `--texture-ink` (white at 0.07–0.08 on dark, `rgb(15 40 24 / 0.07–0.09)` on light) so textures adapt.
Slide layout is almost always `grid grid-cols-1 lg:grid-cols-12 gap-10 lg:gap-16 items-center` with a 5/7 or 6/6 text/visual split.

**Panels on slides:**

- On dark/forest: `rounded-2xl bg-white/5 ring-1 ring-white/10 p-5 sm:p-8`, eyebrow `text-white/50`
- On light: `rounded-2xl bg-white ring-1 ring-slate-200 p-5 sm:p-8`, eyebrow `text-slate-500`
- On mint: `rounded-2xl bg-white ring-1 ring-brand-900/10 p-5`, eyebrow `text-brand-700`
- Feature card on light/mint: `rounded-2xl bg-brand-900 text-white p-6 sm:p-8 shadow-2xl shadow-brand-900/20`, eyebrow `text-lime-400`
- Chips on dark: `rounded-full bg-white/10 px-3 py-1.5 text-[13px] font-medium` with the count in `text-lime-300`
- Divided stat row: `grid gap-px bg-brand-900/15 rounded-xl overflow-hidden` with cells in the slide color (`bg-lime-400 p-5`)

### Textures

Single-color field textures drawn as a CSS mask behind content, filled with `--texture-ink`, so one texture works on
any theme. Add `relative` + `texture-<name>` to the surface:

| Class | Art | Pairs with |
|---|---|---|
| `texture-topo` | topographic contours (`topo.svg`) | intros, heroes, share card |
| `texture-grid` | 48px survey grid | numbers |
| `texture-map` | street map (`map.svg`) | places, utilities, centered card page |
| `texture-dots` | plan-sheet dot grid | months, safety |
| `texture-strata` | soil layers along the bottom (`strata.svg`) | dig sites |

The SVGs (`topo.svg`, `map.svg`, `strata.svg`) ship with this guide in `styleguide/textures/`. Copy them into
`app/assets/images/textures/`, where Propshaft serves them at `/textures/…`. `texture-grid` and `texture-dots` are pure
CSS and need no files. Then add this to `application.css`
(the `@theme` lines go inside the existing `@theme` block):

````css
@theme {
  --animate-nudge: nudge 1.6s ease-in-out infinite;
  @keyframes nudge { 0%, 100% { transform: translateY(0); } 50% { transform: translateY(6px); } }
}

.texture-grid, .texture-topo, .texture-map, .texture-dots, .texture-strata { isolation: isolate; }

.texture-grid::before, .texture-topo::before, .texture-map::before,
.texture-dots::before, .texture-strata::before {
  content: ""; position: absolute; inset: 0; z-index: -1; pointer-events: none;
  background-color: var(--texture-ink, rgb(255 255 255 / 0.06));
}

.texture-grid::before   { mask-image: linear-gradient(to right, #000 1px, transparent 1px), linear-gradient(to bottom, #000 1px, transparent 1px); mask-size: 48px 48px; }
.texture-topo::before   { mask-image: url("/textures/topo.svg"); mask-size: cover; mask-position: center; mask-repeat: no-repeat; }
.texture-map::before    { mask-image: url("/textures/map.svg"); mask-size: 480px 480px; }
.texture-dots::before   { mask-image: radial-gradient(circle, #000 1.4px, transparent 1.7px); mask-size: 22px 22px; }
.texture-strata::before { mask-image: url("/textures/strata.svg"); mask-size: max(100%, 1200px) auto; mask-position: bottom center; mask-repeat: no-repeat; }
````

Set the ink inline when not using `slide_tag`: `texture-topo [--texture-ink:rgb(255_255_255/0.07)]`.

### Glows

One soft blurred circle per dark surface, off a corner, decorative:

```erb
<div class="pointer-events-none absolute -top-32 -right-32 size-[34rem] rounded-full bg-lime-400/10 blur-3xl" aria-hidden="true"></div>
```

Use `bg-lime-400/10`–`/15`; a second, opposite-corner `bg-brand-600/30` glow is fine on a full-page hero. Never on light surfaces.

### Motion

All motion is CSS keyed off an `is-visible` class that the `story` controller adds when a slide crosses the middle of
the screen. Nothing animates on load except the scroll cue.

- **Reveal:** `reveal(step)` = `opacity-0 translate-y-6 transition duration-700 ease-out in-[.is-visible]:opacity-100 in-[.is-visible]:translate-y-0`
    + `motion-reduce:` resets + a delay (`""`, `delay-150`, `delay-300`, `delay-500`, `delay-700` for steps 0–4).
      Stagger kicker → headline → paragraph → visual.
- **Growing bars:** set the target as a CSS var and animate to it:
  `h-0 in-[.is-visible]:h-(--bar) transition-[height] duration-1000 ease-out motion-reduce:h-(--bar) motion-reduce:transition-none`
  with `style="--bar: 64%; transition-delay: <%= index * 60 %>ms"` (width version for horizontal bars).
- **Pop-in grids** (dots, little football fields): `opacity-0 scale-75 in-[.is-visible]:opacity-100 in-[.is-visible]:scale-100 transition duration-300`
  with a per-item `transition-delay`. Cap the count (24–60) and say so ("first 60 shown").
- **Count up:** `count_up(value)` renders the final number server-side and the `count-up` controller animates
  0 → value (1.4s ease-out cubic) once, on first view. Skipped under reduced motion. Numbers ≥100k are shortened (`191k`, `1.25m`).
- **Scroll cue:** `animate-nudge motion-reduce:animate-none` chevron (theme keyframe: 6px bob, 1.6s).

### Story chrome

- **Scroller:** `<main data-controller="story" tabindex="-1" class="fixed inset-0 overflow-y-auto overscroll-none snap-y snap-proximity md:snap-mandatory scroll-smooth focus:outline-none motion-reduce:scroll-auto">`.
  Native scroll, links, and arrow keys do the moving; JS only observes. Set `content_for :body_class, "bg-brand-900"` so overscroll matches.
- **Progress bar:** a floating pill nav `fixed top-3 inset-x-3 sm:inset-x-auto sm:left-1/2 sm:-translate-x-1/2 sm:w-[30rem] z-30 rounded-full bg-brand-900/85 backdrop-blur-md ring-1 ring-white/10 shadow-lg shadow-black/20`
  with a label ("Wrapped <span class="text-lime-400">2026</span>") and one `h-1 rounded-full` segment link per slide, styled by
  `data-state`: `todo` white/20, `done` white/70, `current` lime-400. Give each segment link `py-2 -my-2` for a bigger hit area.
- **Dark header** (hero pages): white logo, `h-6 w-px bg-white/20` divider, `text-[13px] font-semibold text-white/80` app name.
- **Dark footer:** `text-[11px] text-white/40`, links `hover:text-white`, `|`-separated org name.

### Story patterns

#### Giant number slide

Kicker, a lead-in sentence (`text-xl sm:text-2xl font-semibold`), the giant numeral with `count_up`, then the noun
(`text-3xl sm:text-5xl font-extrabold`, ending in a period). Supporting stats sit in a divided stat row at `lg:col-span-5`,
each with value, label, and a one-line `text-[12px]` definition ("Not counting renewals, amendments and other revisions.").

#### Outlined year

Giant year numerals as outline text: `font-extrabold leading-[0.82] tracking-tighter text-transparent [-webkit-text-stroke:2px_var(--color-lime-400)] select-none`,
one line on phones (`text-[30vw]`), stacked "20 / 26" on desktop (`text-[min(19vw,22rem)]`) with the second half filled
lime (`text-lime-400 [-webkit-text-stroke:0]`). Mark it `aria-hidden`.

#### CSS bar chart

```erb
<figure>
  <div class="flex items-end gap-1.5 sm:gap-3 h-64 sm:h-80" role="img" aria-label="Tickets by month: Jan 40, Feb 52, …">
    <% months.each_with_index do |(name, count), index| %>
      <div class="flex-1 h-full flex flex-col justify-end">
        <div class="relative w-full rounded-t-md sm:rounded-t-lg h-0 in-[.is-visible]:h-(--bar) transition-[height] duration-1000 ease-out motion-reduce:h-(--bar) motion-reduce:transition-none <%= peak_month ? "bg-lime-400" : "bg-brand-600" %>"
             style="--bar: <%= percent %>%; transition-delay: <%= index * 60 %>ms"></div>
      </div>
    <% end %>
  </div>
  <div class="mt-3 flex gap-1.5 sm:gap-3 border-t border-slate-200 pt-2" aria-hidden="true">…labels: first letter on phones, 3-letter on sm+…</div>
</figure>
```

Give non-zero values a 2% minimum height so they're visible; label only the highlighted bar with its value.

#### Ranked list

Top five with animated bars (`_ranked_list`, `tone: :dark | :light`): `ol.space-y-4`; each row is a `font-mono text-[13px]`
rank (`01`, accent color), the name `text-[15px] sm:text-[17px] font-semibold truncate`, and the count
`text-[14px] font-semibold tabular-nums` in a muted tone; under it an indented `ml-9 mt-2 h-2 rounded-full` track
(`bg-slate-100` / `bg-white/10`) with a width-animated fill: **#1 lime-400**, the rest brand-600 (light) or brand-300 (dark).
Bar widths are relative to the leader.

#### Dial, timeline, and badge visuals

- **Hour dial** (`hour_dial(hour)`): 24 SVG ticks around a circle at 25% opacity, the favorite hour longer, thicker,
  and lime; the hour itself centered in `text-4xl sm:text-5xl font-extrabold`.
- **Month status row:** `grid grid-cols-6 sm:grid-cols-12 gap-2` of `size-9 rounded-full` markers, `bg-rose-600 text-white`
  with a count for bad months, `bg-lime-400/15 text-lime-300` with a check for clean ones, each with a `title`.
- **Seal:** a `size-60 sm:size-72 rounded-full bg-brand-900 text-lime-400 shadow-2xl` circle with an inset
  `border-2 border-dashed border-lime-400/40` ring and a big centered number ("0 damages").
- **Two-point timeline:** `md:grid-cols-2` cards joined by a `border-t-2 border-dashed border-white/20` line, each with
  a `size-12 rounded-full` numbered node (`font-mono`, first one lime).

#### Share card

A portrait card that doubles as the downloadable image (keep the HTML and the server-rendered PNG in step):
`relative w-full max-w-sm aspect-[4/5] rounded-3xl bg-brand-900 text-white p-6 sm:p-7 flex flex-col overflow-hidden texture-topo shadow-2xl shadow-brand-900/30`,
containing a glow, white logo + `font-mono text-[10px] text-lime-400` label, a `text-7xl` lime number, mini month
bars (`bg-white/20`, peak lime), a `grid-cols-2` fact list over `border-t border-white/15`
(`text-[10px] uppercase text-white/50` labels, `text-[15px] font-bold truncate` values).

Share actions beside it: a lime "Share image" button that stays `hidden` until the `share` controller confirms
`navigator.canShare` with a file (phones), a primary "Download image", and a secondary link out. Explain the flow in one
`text-[12px] text-slate-500` line. Export formats (PDF, PowerPoint) are secondary buttons under a "Keep the whole story" eyebrow.

#### Presentation dashboard

*Illustrative: not yet used in a production app.*

A light page with the shell's header and nav, then sections that use story type for the headline numbers:

```erb
<div class="px-4 sm:px-6 lg:px-16 py-10 sm:py-14 space-y-12">
  <header class="max-w-[60ch]">
    <p class="font-mono text-xs uppercase tracking-widest text-brand-700 mb-4">2026 overview</p>
    <h1 class="text-4xl sm:text-5xl font-extrabold tracking-tight text-balance">Tickets were up 12% on last year.</h1>
    <p class="mt-4 text-lg text-slate-600">One sentence of context and what changed.</p>
  </header>

  <dl class="grid grid-cols-2 lg:grid-cols-4 gap-px bg-slate-200 rounded-xl overflow-hidden">
    <div class="bg-white p-5 lg:p-6">
      <dt class="text-[11px] font-semibold uppercase tracking-wide text-slate-500">Tickets</dt>
      <dd class="mt-2 text-4xl lg:text-5xl font-extrabold tracking-tight tabular-nums"><%= count_up @report.tickets %></dd>
      <dd class="mt-1 text-[12px] text-slate-500">One-line definition of the number.</dd>
    </div>
  </dl>

  <div class="grid grid-cols-1 lg:grid-cols-12 gap-6">
    <section class="lg:col-span-7 rounded-2xl bg-white ring-1 ring-slate-200 p-5 sm:p-8">…CSS bar chart…</section>
    <section class="lg:col-span-5 rounded-2xl bg-white ring-1 ring-slate-200 p-5 sm:p-8">…ranked list…</section>
  </div>
</div>
```

No slides, textures, or glows. Link to the working screens for anything people need to act on.

#### Marketing / landing page

*Illustrative: not yet used in a production app.*

The default for marketing pages is light: the app header's logo lockup, a `text-5xl sm:text-6xl tracking-tight text-balance` hero (normal weight, not extrabold),
a `font-mono text-xs uppercase tracking-widest text-brand-700` kicker, a `text-lg text-slate-600 max-w-[46ch]` lead,
the lime CTA, and a soft gradient panel for the visual:

```erb
<section class="px-4 sm:px-6 lg:px-16 py-16 sm:py-24 grid grid-cols-1 lg:grid-cols-12 gap-12 items-center">
  <div class="lg:col-span-6">
    <p class="font-mono text-xs uppercase tracking-widest text-brand-700 mb-5">USAN 811 | Event tracker</p>
    <h1 class="text-5xl sm:text-6xl tracking-tight text-balance">Every outreach event, covered.</h1>
    <p class="mt-6 text-lg text-slate-600 max-w-[46ch]">What the product does, in one sentence.</p>
    <%= link_to "Request an event", new_request_path, class: "mt-8 inline-flex #{btn_class(:cta)} py-3 text-[14px]" %>
  </div>
  <div class="lg:col-span-6 bg-linear-115 from-white via-brand-50 to-lime-100 rounded-4xl ring-1 ring-brand-900/5 ring-inset p-6 sm:p-10">
    …product screenshot or example cards…
  </div>
</section>
```

Use the dark hero below only for celebratory pages (recaps, campaign launches).

#### Landing and sign-in hero

The dark, celebratory alternative. Full-page `bg-brand-900 texture-topo` with two glows, dark header, then `grid lg:grid-cols-12 gap-12 lg:gap-16 items-center px-4 sm:px-6 lg:px-16`:

- **Left (`lg:col-span-7`):** mono kicker ("USAN 811 | Excavator wrapped"), hero headline with the last words in lime
  ("Your year, <span class="text-lime-400">uncovered.</span>"), a `text-white/70 max-w-[46ch]` lead, and optionally a
  fanned row of example cards (`w-44 rounded-2xl p-5 shadow-2xl shadow-black/30`, rotated `-rotate-3` / `rotate-2 translate-y-4` / `-rotate-1`,
  one lime, one white, one brand-700) labeled "Example cards. Yours use your own tickets." Hide the fan below `sm`.
- **Right (`lg:col-span-5`):** a white `rounded-2xl p-6 sm:p-8 shadow-2xl shadow-black/30` form card using the normal
  form components and a full-width lime CTA, with a `text-[12px] text-slate-400` privacy note underneath.

#### Centered dark card page

For the small steps around a public story (confirm a link, empty year, outage), never inside the app: `relative min-h-dvh overflow-hidden texture-map text-white flex flex-col`,
a top glow, centered white logo, a centered `max-w-sm rounded-2xl bg-white text-slate-900 p-6 sm:p-8 text-center shadow-2xl shadow-black/30` card. Render it from a shared `_centered_card` partial.

#### Light/dark variants of shared partials

Partials used on both dark and light slides take `tone: :dark | :light` and switch accent and muted colors:
lime-400 / brand-700 accents, `text-white/50` / `text-slate-500` labels, `bg-white/10` / `bg-slate-100` tracks,
`bg-lime-400 text-brand-900` / `bg-brand-700 text-white` for the selected pill.

---

## Templates

Copy each file into a new app at the path shown, then replace the `APP_NAME` / `APP_SHORT_NAME` placeholders and fill in `NAV_ITEMS`.

### `app/assets/tailwind/application.css`

````css
@import "tailwindcss";

/*
  USAN internal-app design tokens. Neutrals are Tailwind's stock slate -
  only the brand greens and the lime accent are custom. Don't add colors
  here without updating the style guide (styleguide.md → Palette).
*/
@theme {
  --color-brand-50: #f0f7f1;
  --color-brand-100: #dcebe0;
  --color-brand-200: #b9d7c2;
  --color-brand-300: #8fbd9c;
  --color-brand-600: #2f7a3e;
  --color-brand-700: #1f4d2b;
  --color-brand-800: #173a24;
  --color-brand-900: #0f2818;

  --color-lime-50: #fbfce8;
  --color-lime-100: #f3f6c6;
  --color-lime-300: #dbe36a;
  --color-lime-400: #c3d117;
  --color-lime-500: #aebe14;
  --color-lime-600: #8a9710;
  --color-lime-700: #6d7a0d;

  --font-sans: "Inter", ui-sans-serif, system-ui, sans-serif;
}

/*
  Selected sidebar row. Plain CSS rather than utilities because the accent
  is per-record and data-driven (set inline as --row-color), not a theme color.
*/
.sidebar-row.is-active {
  background: var(--color-brand-50);
  border-left-color: var(--row-color, var(--liaison-color, var(--color-brand-700)));
}
````

### `app/views/layouts/application.html.erb`

````erb
<!DOCTYPE html>
<html>
  <head>
    <title><%= content_for(:title) || "APP_NAME" %></title>
    <meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">

    <%# Remove if the app doesn't ship a Ruby Native mobile shell. %>
    <%= stylesheet_link_tag :ruby_native %>
    <%= csrf_meta_tags %>
    <%= csp_meta_tag %>

    <link rel="preconnect" href="https://fonts.googleapis.com">
    <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
    <link href="https://fonts.googleapis.com/css2?family=Inter:wght@400;500;600;700&display=swap" rel="stylesheet">

    <%# Third-party browser libs load as plain global scripts, not importmap
        ESM pins - their internal workers/globals can fail silently when
        re-exported through an ESM CDN. Uncomment what the app needs. %>
    <%# <script src="https://cdn.jsdelivr.net/npm/chart.js@4"></script> %>

    <%= stylesheet_link_tag "tailwind", "data-turbo-track": "reload" %>
    <%= javascript_importmap_tags %>
  </head>
  <body class="native-inset bg-slate-50 text-slate-900 antialiased text-[14px] font-sans"
        style="--app-header-height: <%= native_app? ? "0px" : "64px" %>;">
    <% if Current.user.present? %>
      <%= render "layouts/nav" unless native_app? %>
      <%= native_tabs_tag %>
    <% end %>
    <%= yield %>
  </body>
</html>
````

### `app/views/layouts/_nav.html.erb`

````erb
<%# Web header. Hidden inside the native app (see layout). Nav items come from
    UiHelper::NAV_ITEMS so desktop and mobile menus can't drift apart. %>
<div data-controller="dropdown">
<header class="h-16 flex items-center gap-3 md:gap-6 px-4 md:px-6 border-b border-slate-200 bg-white">
  <%= link_to root_path, class: "flex items-center gap-2.5 min-w-0" do %>
    <%= image_tag "811 Icon - Right.jpg", class: "w-16 md:w-[100px] h-auto", alt: "USAN" %>
    <div class="h-8 w-px bg-slate-200 mx-1 hidden sm:block"></div>
    <div class="leading-tight text-left hidden sm:block min-w-0">
      <p class="text-sm font-semibold text-slate-900 truncate">APP_SHORT_NAME</p>
      <p class="text-[11px] text-slate-500 truncate"><%= Current.respond_to?(:account) && Current.account ? Current.account.name : "USAN" %></p>
    </div>
  <% end %>

  <nav class="hidden md:flex items-center gap-1 text-[13px] font-medium text-slate-500">
    <% nav_items.each do |label, path| %>
      <%= nav_link_to label, path %>
    <% end %>
  </nav>

  <div class="flex-1"></div>

  <%# The one lime CTA in the header - the app's most common "create" action. %>
  <%# link_to new_thing_path, class: "hidden sm:flex #{btn_class(:cta)}" do %>
    <%# plus_icon %>
    <%# New thing %>
  <%# end %>

  <button type="button" data-action="click->dropdown#toggle" aria-label="Menu"
          class="md:hidden flex items-center justify-center w-9 h-9 -mr-1 rounded-md text-slate-500 hover:bg-slate-50 cursor-pointer border-0 bg-transparent">
    <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" aria-hidden="true"><path d="M4 6h16M4 12h16M4 18h16"/></svg>
  </button>

  <div class="relative pl-3 border-l border-slate-200" data-controller="dropdown">
    <button type="button" data-action="click->dropdown#toggle"
            class="flex items-center gap-2.5 rounded-md p-1 -m-1 hover:bg-slate-50 cursor-pointer border-0 bg-transparent">
      <div class="w-8 h-8 rounded-full bg-brand-700 text-white text-[12px] font-semibold flex items-center justify-center flex-none">
        <%= Current.user.initials %>
      </div>
      <div class="leading-tight text-left hidden lg:block">
        <p class="text-[13px] font-medium text-slate-900"><%= Current.user.short_name %></p>
        <p class="text-[11px] text-slate-500"><%= Current.user.job_title %></p>
      </div>
    </button>

    <div data-dropdown-target="panel"
         class="hidden absolute right-0 top-full mt-1 w-52 bg-white border border-slate-200 rounded-md shadow-lg py-1 z-20">
      <%# Admin / settings links go here %>
      <div class="border-t border-slate-100 mt-1 pt-1">
        <%= button_to "Log out", session_path, method: :delete,
              class: "w-full text-left px-3 py-2 text-[13px] text-slate-700 hover:bg-slate-50 bg-transparent border-0 cursor-pointer" %>
      </div>
    </div>
  </div>
</header>

<div data-dropdown-target="panel" class="hidden md:hidden border-b border-slate-200 bg-white px-3 py-2 space-y-0.5 text-[13px] font-medium text-slate-500">
  <% nav_items.each do |label, path| %>
    <%= nav_link_to label, path, mobile: true %>
  <% end %>
</div>
</div>
````

### `app/views/layouts/mailer.html.erb`

````erb
<!DOCTYPE html>
<html>
  <head>
    <meta content="text/html; charset=UTF-8" http-equiv="Content-Type" />
  </head>
  <body style="margin: 0; padding: 0; background: #f8fafc; font-family: -apple-system, 'Segoe UI', Helvetica, Arial, sans-serif;">
    <div style="max-width: 560px; margin: 0 auto; padding: 32px 16px;">
      <div style="background: #1f4d2b; padding: 16px 24px; border-radius: 8px 8px 0 0;">
        <%= image_tag("811 Icon - Right.jpg", width: "100px", height: "auto", alt: "USAN") %>
        <span style="color: rgba(255,255,255,0.7); font-size: 13px; margin-left: 8px;">APP_SHORT_NAME</span>
      </div>
      <div style="background: #ffffff; padding: 24px; border-radius: 0 0 8px 8px; border: 1px solid #e2e8f0; border-top: none; color: #1e293b; font-size: 14px; line-height: 1.6;">
        <%= yield %>
      </div>
      <p style="text-align: center; color: #94a3b8; font-size: 11px; margin-top: 16px;">
        <%= @account&.name || "APP_SHORT_NAME" %> | This is an automated message.
      </p>
    </div>
  </body>
</html>
````

### `app/helpers/ui_helper.rb`

````ruby
# Shared UI class strings and small components for USAN internal apps.
# Views call these instead of repeating Tailwind strings, so every form
# field, button, and badge looks the same and can only drift in one place.
# See styleguide.md for the full style guide.
module UiHelper
  # [label, path_helper] - drives both the desktop and mobile nav menus.
  # First entry is the app's home section.
  NAV_ITEMS = [
    # ["Dashboard", :dashboard_path],
  ].freeze

  BUTTON_CLASSES = {
    cta: "flex items-center justify-center gap-1.5 bg-lime-400 hover:bg-lime-500 text-brand-900 text-[13px] font-semibold " \
         "px-3.5 py-2 rounded-md shadow-sm shadow-lime-400/30 cursor-pointer border-0",
    primary: "bg-brand-700 hover:bg-brand-800 text-white text-[13px] font-semibold px-4 py-2.5 rounded-md " \
             "cursor-pointer border-0",
    secondary: "text-[12px] font-medium text-brand-700 hover:text-brand-800 border border-slate-200 rounded-md " \
               "px-2.5 py-1.5 bg-white cursor-pointer",
    text: "text-[12px] font-medium text-brand-700 hover:text-brand-800 bg-transparent border-0 cursor-pointer",
    quiet: "text-[13px] font-medium text-slate-500 hover:text-slate-700 bg-transparent border-0 cursor-pointer",
    danger: "text-[12px] text-slate-400 hover:text-rose-600 bg-transparent border-0 cursor-pointer",
    emergency: "flex items-center justify-center gap-1.5 bg-rose-600 hover:bg-rose-700 text-white text-[13px] font-semibold " \
               "px-4 py-2.5 rounded-md cursor-pointer border-0"
  }.freeze

  TAG_CLASSES = {
    neutral: "text-slate-500 bg-slate-100",
    highlight: "text-lime-700 bg-lime-100",
    warning: "text-rose-700 bg-rose-50"
  }.freeze

  LEVEL_BADGE_CLASSES = {
    high: "bg-rose-600 text-white",
    watch: "bg-lime-400 text-brand-900",
    ok: "bg-white text-slate-500 border border-slate-200",
    low: "bg-white text-slate-400 border border-slate-200"
  }.freeze

  def nav_items
    NAV_ITEMS.map { |label, helper| [label, public_send(helper)] }
  end

  def nav_link_to(label, path, mobile: false)
    state = current_page?(path) ? "bg-brand-50 text-brand-700" : "hover:bg-slate-50 hover:text-slate-900"
    shape = mobile ? "block px-3 py-2.5 rounded-md" : "px-3 py-2 rounded-md"
    link_to label, path, class: "#{shape} #{state}"
  end

  def btn_class(kind = :primary)
    BUTTON_CLASSES.fetch(kind)
  end

  def form_field_class
    "w-full px-3 py-2 text-[13px] rounded-md border border-slate-200 bg-white " \
      "focus:outline-none focus:ring-2 focus:ring-brand-600/20 focus:border-brand-600"
  end

  def form_label_class
    "block text-[13px] font-medium text-slate-700 mb-1"
  end

  # Checkboxes and switches are drawn, not native: the real input is hidden
  # (`control_input_class`, which makes it the `peer`) and the drawing that
  # follows it inside the same <label> shows its state. Switches are for one
  # setting that's on or off; checkboxes for picking several from a list.
  def control_input_class = "peer sr-only"

  def switch_track
    tag.span(class: "relative flex-none w-9 h-5 rounded-full bg-slate-200 peer-checked:bg-brand-700 " \
                    "peer-focus-visible:ring-2 peer-focus-visible:ring-brand-600/30 peer-disabled:opacity-50 peer-disabled:cursor-not-allowed " \
                    "transition-colors motion-reduce:transition-none after:absolute after:top-0.5 after:left-0.5 after:w-4 after:h-4 " \
                    "after:rounded-full after:bg-white after:shadow-sm after:transition-transform motion-reduce:after:transition-none " \
                    "peer-checked:after:translate-x-4",
             "aria-hidden": "true")
  end

  def checkbox_box
    tag.span(icon("M5 12l5 5L20 7", size: 12, stroke: "3"),
             class: "flex-none w-4 h-4 rounded border border-slate-300 bg-white text-white flex items-center justify-center " \
                    "peer-checked:bg-brand-700 peer-checked:border-brand-700 peer-focus-visible:ring-2 peer-focus-visible:ring-brand-600/30 " \
                    "peer-disabled:opacity-50 transition-colors motion-reduce:transition-none [&>svg]:opacity-0 peer-checked:[&>svg]:opacity-100",
             "aria-hidden": "true")
  end

  def eyebrow(text, tag: :h2, **opts)
    content_tag(tag, text, class: class_names("text-[11px] font-semibold uppercase tracking-wide text-slate-500", opts[:class]))
  end

  def tag_pill(text, kind = :neutral)
    content_tag(:span, text, class: "text-[11px] font-medium px-1.5 py-0.5 rounded #{TAG_CLASSES.fetch(kind)}")
  end

  # level: :high / :watch / :ok / :low. reason shows as a hover tooltip.
  def level_badge(level, reason: nil)
    content_tag(:span, level.to_s.upcase,
                class: "text-[10px] font-semibold px-1.5 py-0.5 rounded #{LEVEL_BADGE_CLASSES.fetch(level, LEVEL_BADGE_CLASSES[:ok])}",
                title: reason)
  end

  def stat_tile(label, value)
    tag.div(class: "border border-slate-200 rounded-lg p-3 bg-white") do
      tag.p(label, class: "text-[11px] text-slate-400") +
        tag.p(value, class: "text-[20px] font-semibold text-slate-900")
    end
  end

  def flash_messages
    safe_join([
      (tag.p(flash[:alert], id: "alert", class: "py-2 px-3 bg-red-50 mb-5 text-red-700 text-[13px] font-medium rounded-md") if flash[:alert]),
      (tag.p(flash[:notice], id: "notice", class: "py-2 px-3 bg-green-50 mb-5 text-green-700 text-[13px] font-medium rounded-md") if flash[:notice])
    ].compact)
  end

  def plus_icon(size: 15)
    tag.svg(tag.path(d: "M12 5v14M5 12h14"), width: size, height: size, viewBox: "0 0 24 24", fill: "none",
            stroke: "currentColor", "stroke-width": "2.5", "stroke-linecap": "round", "aria-hidden": "true")
  end

  # "3h 15m" / "52m"
  def format_minutes(minutes)
    return nil if minutes.nil?

    hours, mins = minutes.divmod(60)
    hours.positive? ? "#{hours}h #{mins}m" : "#{mins}m"
  end
end
````

### `config/ruby_native.yml`

````yaml
# USAN defaults for the Ruby Native shell. https://rubynative.com/docs
app:
  mode: advanced

appearance:
  tint_color: "#1f4d2b"        # brand-700
  background_color: "#FFFFFF"
  navbar:
    # No logo - each screen sets its own title via native_navbar_tag.
    background_color: "#FFFFFF"
    foreground_color: "#0f2818" # brand-900
    status_bar: dark

# Mirror the primary web nav (max 5). Icons are SF Symbols / Material.
tabs:
  - title: Home
    path: /
    icon: house
````

### `app/javascript/controllers/dropdown_controller.js`

````js
import { Controller } from "@hotwired/stimulus"

// Generic toggle-a-panel-on-click dropdown, closing on an outside click
// or Escape - used by the nav's user menu, but not specific to it.
export default class extends Controller {
  static targets = ["panel"]

  connect() {
    this.outsideClickListener = (event) => {
      if (!this.element.contains(event.target)) this.close()
    }
    document.addEventListener("click", this.outsideClickListener)
  }

  disconnect() {
    document.removeEventListener("click", this.outsideClickListener)
  }

  toggle() {
    this.panelTarget.classList.toggle("hidden")
  }

  close() {
    this.panelTarget.classList.add("hidden")
  }
}
````

### `app/javascript/controllers/auto_submit_controller.js`

````js
import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  submit() {
    this.element.requestSubmit()
  }

  debouncedSubmit() {
    clearTimeout(this.timeout)
    this.timeout = setTimeout(() => this.submit(), 300)
  }
}
````

### `app/javascript/controllers/mobile_tabs_controller.js`

````js
import { Controller } from "@hotwired/stimulus"

// Below the md breakpoint, the map page's two tabs (list / map) can't both
// fit on screen at once, so this shows one at a time. At md and up,
// Tailwind's `md:flex` classes keep both panes visible no matter what this
// toggles, so it has no visible effect on desktop.
export default class extends Controller {
  static targets = ["pane", "tabButton"]

  show(event) {
    this.showTab(event.currentTarget.dataset.tab)
  }

  showMap() {
    this.showTab("map")
  }

  showTab(tab) {
    this.paneTargets.forEach((pane) => pane.classList.toggle("hidden", pane.dataset.tab !== tab))
    this.tabButtonTargets.forEach((button) => {
      const active = button.dataset.tab === tab
      button.classList.toggle("border-brand-700", active)
      button.classList.toggle("text-brand-700", active)
      button.classList.toggle("border-transparent", !active)
      button.classList.toggle("text-slate-500", !active)
    })
  }
}
````

### `app/javascript/controllers/bottom_sheet_controller.js`

````js
import { Controller } from "@hotwired/stimulus"

// Below the md breakpoint, the map's event-detail frame renders as a
// draggable bottom sheet over the map (Apple/Google Maps style) instead of
// its own 380px rail. At md and up this is a no-op - every method bails out
// via isDesktop() and `md:` classes on the target put the sheet back to a
// plain static column, so desktop is untouched.
const SNAP_POINTS = { hidden: 0, peek: 0.14, half: 0.5, expanded: 0.88 }

export default class extends Controller {
  static targets = ["sheet", "handle"]
  static values = { initial: { type: String, default: "hidden" } }

  connect() {
    this.state = this.initialValue
    this.mediaQuery = window.matchMedia("(min-width: 768px)")
    this.onBreakpointChange = () => this.syncBreakpoint()
    this.mediaQuery.addEventListener("change", this.onBreakpointChange)
    this.syncBreakpoint()
  }

  disconnect() {
    this.mediaQuery.removeEventListener("change", this.onBreakpointChange)
  }

  isDesktop() {
    return this.mediaQuery.matches
  }

  syncBreakpoint() {
    if (this.isDesktop()) {
      this.sheetTarget.classList.remove("hidden")
      this.sheetTarget.style.height = ""
      this.sheetTarget.style.transition = ""
    } else {
      this.applyState(this.state)
    }
  }

  // Called after the event_detail turbo-frame loads - shows the sheet at
  // its default height, or hides it entirely when the loaded frame is the
  // empty state (see data-detail-empty in events/_detail_empty.html.erb).
  syncFrame(event) {
    if (this.isDesktop()) return
    const isEmpty = event.currentTarget.querySelector("[data-detail-empty]") !== null
    this.applyState(isEmpty ? "hidden" : "half")
  }

  applyState(state) {
    this.state = state
    if (this.isDesktop()) return

    this.sheetTarget.style.transition = "height 0.2s ease-out"
    if (state === "hidden") {
      this.sheetTarget.classList.add("hidden")
      this.sheetTarget.style.height = ""
    } else {
      this.sheetTarget.classList.remove("hidden")
      this.sheetTarget.style.height = `${SNAP_POINTS[state] * 100}%`
    }
  }

  dragStart(event) {
    if (this.isDesktop()) return
    this.dragging = true
    this.startY = event.clientY
    this.startHeight = this.sheetTarget.getBoundingClientRect().height
    this.containerHeight = this.sheetTarget.parentElement.getBoundingClientRect().height
    this.sheetTarget.style.transition = "none"
    this.handleTarget.setPointerCapture(event.pointerId)
  }

  dragMove(event) {
    if (!this.dragging) return
    const delta = this.startY - event.clientY
    const min = this.containerHeight * SNAP_POINTS.peek
    const max = this.containerHeight * SNAP_POINTS.expanded
    const height = Math.min(Math.max(this.startHeight + delta, min), max)
    this.sheetTarget.style.height = `${height}px`
    event.preventDefault()
  }

  dragEnd(event) {
    if (!this.dragging) return
    this.dragging = false
    this.handleTarget.releasePointerCapture(event.pointerId)

    const ratio = this.sheetTarget.getBoundingClientRect().height / this.containerHeight
    const nearest = Object.keys(SNAP_POINTS)
      .filter((name) => name !== "hidden")
      .reduce((best, name) => (Math.abs(ratio - SNAP_POINTS[name]) < Math.abs(ratio - SNAP_POINTS[best]) ? name : best), "peek")
    this.applyState(nearest)
  }
}
````

### `app/javascript/controllers/bar_chart_controller.js`

````js
import { Controller } from "@hotwired/stimulus"

// The controller's own element must be a <canvas> - Chart.js draws
// directly onto it, it isn't a wrapper/target situation like the map.
// Chart.js is loaded as a plain global script in the layout, not an ESM
// import - see the layout comment for why.
export default class extends Controller {
  static values = {
    labels: Array,
    values: Array,
    colors: Array
  }

  connect() {
    this.chart = new Chart(this.element, {
      type: "bar",
      data: {
        labels: this.labelsValue,
        datasets: [
          {
            data: this.valuesValue,
            backgroundColor: this.hasColorsValue ? this.colorsValue : "#2f7a3e",
            borderRadius: 4,
            maxBarThickness: 28
          }
        ]
      },
      options: {
        responsive: true,
        maintainAspectRatio: false,
        plugins: {
          legend: { display: false },
          tooltip: { displayColors: false }
        },
        scales: {
          y: { beginAtZero: true, ticks: { precision: 0 } },
          x: { grid: { display: false } }
        }
      }
    })
  }

  disconnect() {
    this.chart?.destroy()
  }
}
````

### `app/javascript/controllers/story_controller.js`

Story surfaces only. Don't copy it into an app that has none.

````js
import { Controller } from "@hotwired/stimulus"

// The wrapped story is one scroll-snapped column of slides. This watches
// which slide holds the middle of the screen so its entrance animations play
// (slides key off the is-visible class with in-[.is-visible] utilities) and
// the progress bar can show where you are. Scrolling, the progress links, and
// arrow keys are all native, so nothing here moves the page.
export default class extends Controller {
  static targets = ["slide", "step"]

  connect() {
    // Focus the scroller so arrow keys and space work without a click first.
    this.element.focus({ preventScroll: true })

    // A thin band across the middle of the screen, rather than a visibility
    // threshold, so slides taller than the screen still register.
    this.observer = new IntersectionObserver((entries) => this.update(entries), {
      root: this.element,
      rootMargin: "-45% 0px -45% 0px"
    })
    this.slideTargets.forEach((slide) => this.observer.observe(slide))
  }

  disconnect() {
    this.observer.disconnect()
  }

  update(entries) {
    entries.filter((entry) => entry.isIntersecting).forEach((entry) => {
      entry.target.classList.add("is-visible")
      this.mark(this.slideTargets.indexOf(entry.target))
    })
  }

  mark(current) {
    this.stepTargets.forEach((step, index) => {
      step.dataset.state = index < current ? "done" : index === current ? "current" : "todo"
      step.toggleAttribute("aria-current", index === current)
    })
  }
}
````

### `app/javascript/controllers/count_up_controller.js`

Story surfaces only. Don't copy it into an app that has none.

````js
import { Controller } from "@hotwired/stimulus"

// Big numbers count up from zero the first time they scroll into view. The
// server renders the final value, so with reduced motion (or before this
// connects) the real number is simply there.
export default class extends Controller {
  static values = { to: Number, decimals: { type: Number, default: 0 }, suffix: String }

  connect() {
    if (window.matchMedia("(prefers-reduced-motion: reduce)").matches) return

    this.final = this.element.textContent
    this.format = new Intl.NumberFormat("en-US", {
      minimumFractionDigits: this.decimalsValue,
      maximumFractionDigits: this.decimalsValue
    })
    this.element.textContent = this.label(0)

    this.observer = new IntersectionObserver(([entry]) => {
      if (!entry.isIntersecting) return
      this.observer.disconnect()
      this.run()
    }, { threshold: 0.6 })
    this.observer.observe(this.element)
  }

  disconnect() {
    this.observer?.disconnect()
    if (this.final) this.element.textContent = this.final
  }

  run() {
    const start = performance.now()
    const duration = 1400

    const step = (now) => {
      const progress = Math.min((now - start) / duration, 1)
      const eased = 1 - Math.pow(1 - progress, 3)
      this.element.textContent = this.label(this.toValue * eased)
      if (progress < 1) requestAnimationFrame(step)
      else this.element.textContent = this.final
    }
    requestAnimationFrame(step)
  }

  // "191k", "1.25m": short big numbers keep their suffix while counting.
  label(value) {
    return this.format.format(value) + this.suffixValue
  }
}
````

### `app/javascript/controllers/selection_controller.js`

````js
import { Controller } from "@hotwired/stimulus"

// Row checkboxes with a select-all box and a live count of what's ticked.
export default class extends Controller {
  static targets = ["all", "row", "count", "action"]

  connect() {
    this.update()
  }

  toggleAll() {
    this.rowTargets.forEach((box) => (box.checked = this.allTarget.checked))
    this.update()
  }

  update() {
    const selected = this.rowTargets.filter((box) => box.checked).length
    this.countTarget.textContent = selected
    this.actionTargets.forEach((button) => (button.disabled = selected === 0))
    if (this.hasAllTarget) {
      this.allTarget.checked = selected > 0 && selected === this.rowTargets.length
      this.allTarget.indeterminate = selected > 0 && selected < this.rowTargets.length
    }
  }
}
````


## Response bar, countdowns and page transitions

- **Response bar** (`response_progress_bar(ticket, threads:, size:)`): one rounded segment per routed
  utility, `gap-0.5`, `h-1` (cards, lists) or `h-2` (ticket page). `bg-slate-200` no answer,
  `bg-brand-600` answered and work may proceed, `bg-amber-500` an answer that holds work. Each
  segment's title names the utility and code; the bar has an `aria-label` summary. Never on
  planning tickets. Utilities and locators only ever see their own threads in it.
- **Live countdown** (`live_countdown(time, passed:, refresh:)`): "in 3 h 12 min", refreshed every
  30 s by `countdown_controller`, `aria-live="off"`. With `refresh: true` the page reloads when the
  moment passes (the ticket's state just changed).
- **Page transitions:** Turbo's View Transitions cross-fade (140 ms), switched off under
  `prefers-reduced-motion`. Don't add per-element transition names to the header: its dropdowns
  must not be clipped.
