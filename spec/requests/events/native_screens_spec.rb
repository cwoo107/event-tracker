require "rails_helper"

# The events screens inside the Ruby Native app: the map as the Events tab's
# root, the list, an event's own pushed screen, and edit/new/candidates as
# native modals. Each example also checks the web keeps what it had (the
# desktop three-pane map, the table, the calendar pop-up).
RSpec.describe "Events in the native app", type: :request do
  let(:ios_app) { { "User-Agent" => "Ruby Native iOS/1.0/1 iOS/26.0/23A RubyNative/0.21.4" } }
  let(:android_app) { { "User-Agent" => "Ruby Native Android/1.0/1 Android/16/BP2A RubyNative/0.21.4" } }
  let(:turbo_stream) { { "Accept" => "text/vnd.turbo-stream.html, text/html" } }

  let(:account) { create(:account) }
  let(:admin) { create(:user, :admin, account: account) }
  let(:liaison) { create(:liaison, account: account) }
  let(:event) do
    create(:event, account: account, title: "Woodland Ag Day", venue_name: "Yolo Fairgrounds", requester_name: "Pat Lee",
                   requester_phone: "(530) 555-0100", requester_email: "pat@example.com", general_notes: "Park in lot B")
  end

  before do
    create(:assignment_setting, account: account)
    sign_in_as(admin)
  end

  def page
    Nokogiri::HTML(response.body)
  end

  def navbar
    page.at_css("[data-native-navbar]")
  end

  def menu_titles
    navbar.css("[data-native-menu-item]").map { |item| item["data-native-title"] }
  end

  describe "an event's own screen (GET /events/:id)" do
    it "is a pushed screen titled with the event, not the map" do
      get event_path(event), headers: ios_app

      expect(response).to have_http_status(:ok)
      expect(navbar["data-native-navbar"]).to eq("Woodland Ag Day")
      expect(response.body).to include("Yolo Fairgrounds", "Park in lot B", "Schedule", "Requester", "Activity")
      expect(response.body).not_to include('id="event_detail"', 'data-controller="mapbox"', 'id="sidebar_lists"')
    end

    it "shares the event and offers its actions in a navbar menu, clicking the controls on the page" do
      get event_path(event), headers: ios_app

      share = navbar.at_css("[data-native-share]")
      expect(share["data-native-share-url"]).to eq(event_url(event))
      expect(menu_titles).to eq([ "Edit event", "Auto-assign", "Ranked suggestions", "Mark complete" ])
      clicks = navbar.css("[data-native-menu-item][data-native-click]").map { |item| item["data-native-click"] }
      clicks.each { |selector| expect(page.at_css(selector)).to be_present, "nothing on the page matches #{selector}" }
      expect(page.at_css("#event_ranked_suggestions")["data-native-presentation"]).to eq("modal")
    end

    it "offers reassign, add and a destructive unassign once someone is hosting" do
      event.assign_to!(liaison, by: admin)

      get event_path(event), headers: ios_app

      expect(menu_titles).to eq([ "Edit event", "Reassign", "Add liaison", "Mark complete", "Unassign all" ])
      unassign = navbar.at_css("[data-native-title='Unassign all']")
      expect(unassign["data-native-destructive"]).to eq("")
      expect(page.at_css("#event_unassign_all")["data-turbo-confirm"]).to be_present
      expect(page.at_css("#event_unassign_all")["data-native-haptic"]).to eq("warning")
      expect(page.at_css("#event_add_liaison")["data-native-presentation"]).to eq("modal")
    end

    it "drops Mark complete once the event is completed" do
      event.assign_to!(liaison, by: admin)
      event.complete!(by: admin)

      get event_path(event), headers: ios_app

      expect(menu_titles).not_to include("Mark complete")
      expect(page.at_css("#event_complete")).to be_nil
    end

    it "puts directions, call, text and email one tap away, in the phone's own apps" do
      get event_path(event), headers: ios_app

      expect(page.at_css("a[href^='maps://']").text).to include("Directions")
      expect(page.css("a[href='tel:5305550100']")).to be_present
      expect(page.at_css("a[href='sms:5305550100']").text).to include("Text")
      expect(page.css("a[href='mailto:pat@example.com']")).to be_present

      get event_path(event), headers: android_app
      expect(page.at_css("a[href^='geo:']").text).to include("Directions")
    end

    it "lets a host tick off materials" do
      item = create(:event_material_item, event: event, material_item: create(:material_item, account: account, name: "Shovel flags"),
                                          quantity: 3, checked: false)

      get event_path(event), headers: ios_app

      form = page.at_css("form[action='#{event_checklist_item_path(event, item)}']")
      expect(form.at_css("input[name='checked']")["value"]).to eq("true")
      expect(form.at_css("button")["data-native-haptic"]).to eq("selection")
      expect(response.body).to include("Shovel flags", "0 of 1")
    end

    it "offers the camera and the photo library for photos, each opening full size in the phone's viewer" do
      event.photos.attach(fixture_file_upload("photo.jpg", "image/jpeg"))

      get event_path(event), headers: ios_app

      camera = page.at_css("##{ActionView::RecordIdentifier.dom_id(event, :camera)}")
      library = page.at_css("##{ActionView::RecordIdentifier.dom_id(event, :library)}")
      expect(camera["capture"]).to eq("environment")
      expect(camera["multiple"]).to be_nil
      expect(library["multiple"]).to eq("multiple")
      expect([ camera, library ].map { |input| input["data-direct-upload-url"] }).to all(be_present)
      expect(page.at_css("form[data-controller~='upload-progress']")).to be_present
      expect(page.at_css("a[href*='disposition=attachment']")).to be_present
    end

    it "is still the map with the event selected on the web" do
      get event_path(event)

      expect(response.body).to include('id="event_detail"', 'data-controller="mapbox"')
      expect(response.body).not_to include("data-native-navbar=\"Woodland Ag Day\"")
    end
  end

  describe "the Events tab root (GET /map)" do
    let!(:hosted) { create(:event, account: account, title: "Hosted Expo").tap { |hosted| hosted.assign_to!(liaison, by: admin) } }

    it "is a full-screen map with Map | List segments, a new-request button and no pull-to-refresh" do
      get map_path, headers: ios_app

      expect(navbar["data-native-pull-to-refresh"]).to eq("false")
      segments = navbar.css("[data-native-segment]").map { |segment| [ segment["data-native-title"], segment["data-native-href"] ] }
      expect(segments).to eq([ [ "Map", map_path ], [ "List", events_path ] ])
      expect(navbar.at_css("[data-native-segment][data-native-selected]")["data-native-title"]).to eq("Map")
      expect(navbar.at_css("[data-native-button][data-native-href='#{new_event_path}']")).to be_present

      expect(page.at_css("div.h-app-screen[data-controller='selection']")).to be_present
      expect(response.body).not_to include('data-controller="selection mobile-tabs"', "bottom-sheet")
      markers = JSON.parse(page.at_css("[data-map-events]")["data-map-events"])
      expect(markers.map { |marker| marker["id"] }).to include(hosted.id)
    end

    it "filters the markers with chips that update only the marker frame" do
      get map_path(liaison: liaison.id), headers: ios_app

      form = page.at_css("form[data-turbo-frame='sidebar_lists']")
      expect(form.css("select").map { |select| select["name"] }).to eq(%w[liaison type])
      expect(form.at_css("turbo-frame#sidebar_lists")).to be_present
      markers = JSON.parse(page.at_css("[data-map-events]")["data-map-events"])
      expect(markers.map { |marker| marker["id"] }).to eq([ hosted.id ])
    end

    it "answers a marker tap with a preview card that opens the event's own screen" do
      get event_path(hosted), headers: ios_app.merge("Turbo-Frame" => "event_detail")

      frame = page.at_css("turbo-frame#event_detail")
      expect(frame.text).to include("Hosted Expo", "Directions")
      details = frame.css("a[href='#{event_path(hosted)}']")
      expect(details.map { |link| link["data-turbo-frame"] }).to all(eq("_top"))
      expect(frame.at_css("[data-route-geometry]")).to be_present
    end

    it "keeps the desktop three-pane map on the web" do
      get map_path

      expect(response.body).to include('data-controller="selection mobile-tabs"', 'data-controller="bottom-sheet"')
    end
  end

  describe "the List segment (GET /events)" do
    let!(:upcoming) { create(:event, account: account, title: "Spring Expo", city: "Davis") }

    it "lists events by day with filter chips that replace the screen" do
      get events_path, headers: ios_app

      expect(navbar.at_css("[data-native-segment][data-native-selected]")["data-native-title"]).to eq("List")
      form = page.at_css("form[role='search']")
      expect(form["data-turbo-action"]).to eq("replace")
      expect(form.css("select").map { |select| select["name"] }).to eq(%w[when status liaison type])
      expect(form.at_css("input[type='search']")["enterkeyhint"]).to eq("search")
      expect(page.at_css("a[href='#{event_path(upcoming)}']").text).to include("Spring Expo")
      expect(response.body).not_to include("<table")
    end

    it "marks a cancelled event as cancelled rather than leaving its row bare" do
      cancelled = create(:event, account: account, title: "Rained-out Fair", status: :cancelled)

      get events_path, headers: ios_app

      expect(page.at_css("a[href='#{event_path(cancelled)}']").text).to include("Cancelled")
      expect(page.at_css("a[href='#{event_path(upcoming)}']").text).not_to include("Cancelled")
    end

    it "carries the shared filters to the Map segment" do
      get events_path(liaison: "unassigned"), headers: ios_app

      map_segment = navbar.at_css("[data-native-segment][data-native-title='Map']")
      expect(map_segment["data-native-href"]).to eq(map_path(liaison: "unassigned"))
    end

    it "is still the table on the web" do
      get events_path

      expect(response.body).to include("<table")
    end
  end

  describe "editing (GET /events/:id/edit)" do
    it "is a native form modal whose Save clicks the hidden web submit" do
      get edit_event_path(event), headers: ios_app

      expect(page.at_css("[data-native-form]")).to be_present
      expect(navbar["data-native-navbar"]).to eq("Edit event")
      submit = navbar.at_css("[data-native-submit-button]")
      expect(submit["data-native-click"]).to eq("#event_form_submit")
      expect(page.at_css("#event_form_submit")).to be_present
      expect(page.at_css("#event_form_submit").ancestors("div").first["class"]).to include("native-hidden")
      expect(response.body).not_to include('id="event_detail"')
      expect(page.at_css("input[name='event[estimated_attendees]']")["inputmode"]).to eq("numeric")
    end

    it "re-renders the modal with errors" do
      patch event_path(event), params: { event: { title: "" } }, headers: ios_app

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("Fix the following before saving")
      expect(page.at_css("[data-native-form]")).to be_present
      expect(response.body).not_to include('id="event_detail"')
    end

    it "goes back to the event once saved" do
      patch event_path(event), params: { event: { title: "Renamed" } }, headers: ios_app

      expect(response).to redirect_to(event_path(event))
      expect(event.reload.title).to eq("Renamed")
    end

    it "keeps a host's ticks when the form is saved" do
      ticked = create(:event_material_item, event: event, material_item: create(:material_item, account: account), checked: true)
      unticked = create(:event_material_item, event: event, material_item: create(:material_item, account: account), checked: false)

      patch event_path(event), params: { event: { title: event.title },
                                         materials: { ticked.material_item_id => { checked: "1", quantity: "4" },
                                                      unticked.material_item_id => { checked: "1", quantity: "2" } } }

      expect(ticked.reload).to have_attributes(checked: true, quantity: 4)
      expect(unticked.reload).to have_attributes(checked: false, quantity: 2)
    end

    it "shows a material that's on the event but not yet ticked as included" do
      item = create(:event_material_item, event: event, material_item: create(:material_item, account: account), checked: false)

      get edit_event_path(event), headers: ios_app

      expect(page.at_css("input[name='materials[#{item.material_item_id}][checked]']")["checked"]).to eq("checked")
    end
  end

  describe "a new event request (GET /events/new)" do
    it "is a native form modal with Create in the navbar" do
      get new_event_path, headers: ios_app

      expect(page.at_css("[data-native-form]")).to be_present
      expect(navbar["data-native-navbar"]).to eq("New event")
      expect(navbar.at_css("[data-native-submit-button]")["data-native-title"]).to eq("Create")
      expect(page.at_css("#event_form_submit")).to be_present
    end

    it "is titled for converting a Google Calendar item" do
      create(:google_calendar_connection, account: account)
      external = create(:external_calendar_event, account: account)

      get new_event_path(external_calendar_event_id: external.id), headers: ios_app

      expect(navbar["data-native-navbar"]).to eq("Convert to event")
      expect(response.body).to include(%(value="#{external.id}"))
    end
  end

  describe "ranked suggestions (GET /events/:id/candidates)" do
    before { liaison }

    it "is a native modal of candidates, not the map" do
      get candidates_event_path(event), headers: ios_app

      expect(response).to have_http_status(:ok)
      expect(page.at_css("[data-native-presentation='modal']")).to be_present
      expect(navbar["data-native-navbar"]).to eq("Ranked suggestions")
      expect(response.body).to include(liaison.name, "Assign")
      expect(response.body).not_to include('id="event_detail"')
    end

    it "is titled for adding a co-host" do
      event.assign_to!(create(:liaison, account: account), by: admin)

      get candidates_event_path(event, mode: "add"), headers: ios_app

      expect(navbar["data-native-navbar"]).to eq("Add a liaison")
    end

    it "assigns and goes back to the event" do
      post assign_candidate_event_path(event), params: { liaison_id: liaison.id }, headers: ios_app

      expect(response).to redirect_to(event_path(event))
      expect(event.reload.liaisons).to eq([ liaison ])
    end

    it "is still the map's detail panel on the web" do
      get candidates_event_path(event)

      expect(response.body).to include('id="event_detail"', "Ranked suggestions")
    end
  end

  describe "the calendar pop-up" do
    it "isn't rendered in the app, so its links navigate natively" do
      get calendar_path, headers: ios_app
      expect(response.body).not_to include("<dialog")

      get calendar_path
      expect(response.body).to include("<dialog")
    end

    it "shows a Google Calendar item as a screen of its own in the app" do
      create(:google_calendar_connection, account: account)
      external = create(:external_calendar_event, account: account, title: "Board meeting")

      get external_calendar_event_path(external), headers: ios_app

      expect(response).to have_http_status(:ok)
      expect(navbar).to be_present
      expect(page.at_css("turbo-frame#modal")["target"]).to eq("_top")
      expect(page.at_css("a[href='#{new_event_path(external_calendar_event_id: external.id)}']")).to be_present

      get external_calendar_event_path(external)
      expect(response).to have_http_status(:redirect)
    end
  end

  describe "photos" do
    it "toasts the upload in the app" do
      post event_photos_path(event), params: { event: { photos: [ fixture_file_upload("photo.jpg", "image/jpeg") ] } },
                                     headers: ios_app.merge(turbo_stream)

      expect(page.at_css("[data-native-toast]")["data-native-toast-message"]).to eq("1 photo added.")
    end

    # Both pickers post in one form; a scalar event[photos] beside
    # event[photos][] makes Rack reject every upload with a 400.
    it "names the camera and library pickers alike, so either one uploads" do
      get event_path(event), headers: ios_app

      pickers = page.css("form[action='#{event_photos_path(event)}'] input[type='file']")
      expect(pickers.size).to eq(2)
      expect(pickers.map { |input| input["name"] }.uniq).to eq([ "event[photos][]" ])
    end

    it "accepts the upload as the app's form posts it, with the camera field left empty" do
      post event_photos_path(event), params: "event[photos][]=&event[photos][]=#{ActiveStorage::Blob.create_and_upload!(io: file_fixture("photo.jpg").open, filename: "photo.jpg").signed_id}",
                                     headers: ios_app.merge(turbo_stream).merge("Content-Type" => "application/x-www-form-urlencoded")

      expect(response).to have_http_status(:ok)
      expect(event.reload.photos.count).to eq(1)
    end

    it "keeps nothing about the photos outside the gallery an upload replaces" do
      event.photos.attach(io: file_fixture("photo.jpg").open, filename: "photo.jpg", content_type: "image/jpeg")

      get event_path(event), headers: ios_app

      expect(page.at_css("h2#event-photos").text.strip).to eq("Photos")
    end

    it "keeps the web gallery as it was" do
      post event_photos_path(event), params: { event: { photos: [ fixture_file_upload("photo.jpg", "image/jpeg") ] } },
                                     headers: turbo_stream

      expect(response.body).not_to include("data-native-toast")
      expect(response.body).to include("Add photos", 'target="_blank"')
    end
  end
end
