class EventsController < ApplicationController
  # new/create/show/edit/update also run inside the calendar's pop-up
  # (turbo frame "modal"): the :modal variant templates render there, and
  # a successful save refreshes the calendar instead of redirecting.
  include ModalFrame

  # In the Ruby Native app these screens are native screens rather than
  # panes of the desktop's three-column map: the map is its own tab root,
  # an event's detail pushes onto the stack, and edit/new/candidates slide
  # up as native modals. The :native variant templates (map, show, edit,
  # candidates, index) are those screens; the web templates are untouched.
  before_action :set_native_variant

  # A calendar day click (?date=) prefills this window on that day.
  CALENDAR_DAY_START_HOUR = 10
  CALENDAR_DAY_END_HOUR = 12

  before_action :set_event, only: %i[show edit update candidates auto_assign assign_candidate unassign complete]

  # GET /events - the same events as the map, as a sortable, paginated
  # table. Shares the map's search/type/liaison filters (EventFilter) so
  # the Map | Table toggle carries them across, plus table-only status and
  # timeframe filters. Defaults to upcoming events so the list stays short.
  def index
    @filter = EventFilter.new(account: Current.account, params: params, default_timeframe: "upcoming")
    @events = @filter.paginated_events
  end

  # GET / and GET /map - the main screen: sidebar + map + (optionally) a
  # selected event's detail panel, filtered by the sidebar's search/type form.
  def map
    load_sidebar_events
    @selected_event = Current.account.events.includes(detail_includes).find(params[:event_id]) if params[:event_id].present?
  end

  # GET /events/:id - same screen with this event pre-selected. Rendering
  # the :map template (rather than a separate show.html.erb) means direct
  # navigation here gets the full sidebar+map context, while a sidebar row
  # or map marker click (data-turbo-frame="event_detail") only swaps the
  # detail panel, since that's the only part inside that frame.
  #
  # In the app a direct visit is the pushed detail screen
  # (show.html+native.erb). A map marker's tap is still a frame request
  # ("event_detail"), answered by the native map's preview card below.
  def show
    return if modal_frame_request? # show.html+modal.erb
    return if native_app? && !turbo_frame_request? # show.html+native.erb

    @selected_event = @event
    load_sidebar_events
    render :map
  end

  def new
    @event = Current.account.events.new(prep_minutes: 30, teardown_minutes: 30, state: "CA", **calendar_day_schedule)
    @event.assign_attributes(external_calendar_event.to_event_attributes) if external_calendar_event
  end

  def create
    @event = Current.account.events.new(event_params)
    apply_requester_defaults!

    if save_event_adopting(external_calendar_event)
      @event.refresh_drive_times_later

      assignments = assign_requested_hosts!
      assignments.each { |assignment| AssignmentAnnouncement.new(assignment).deliver_later }
      NewRequestAlert.new(@event, by: Current.user).deliver_later
      return close_modal_and_refresh if modal_frame_request?

      assigned_to_me = assignments.any? { |assignment| assignment.user_id == Current.user.id }
      redirect_to event_path(@event), notice: assigned_to_me ? "Event created and assigned to you." : "Event created."
    else
      render :new, status: :unprocessable_entity
    end
  end

  # GET /events/:id/edit - same "replace the card inside the frame" pattern
  # as #candidates, so editing feels like a mode of the detail panel
  # rather than a separate page.
  def edit
    return if modal_frame_request? || native_app? # edit.html+modal.erb / edit.html+native.erb

    @selected_event = @event
    @editing_event = true
    load_sidebar_events
    render :map
  end

  # Full page redirect on both success and failure (turbo_frame: "_top" on
  # the form - see _edit_form.html.erb) since edited fields like title,
  # date, or location show up in the sidebar rows and map markers too, not
  # just this card.
  def update
    # Photos chosen on the edit form are added to the existing ones, not a
    # replacement set (plain has_many_attached assignment replaces).
    @event.assign_attributes(event_params.except(:photos))
    @event.add_photos(event_params[:photos])
    apply_requester_defaults!

    if @event.save
      @event.refresh_drive_times_later if @event.saved_change_to_drive_inputs?
      RescheduleNotice.new(@event, by: Current.user).deliver_later
      sync_material_items!
      return close_modal_and_refresh if modal_frame_request?

      # In the app this closes the edit modal and reloads the detail
      # screen that opened it; on the web it's the same redirect as ever.
      refresh_or_redirect_to event_path(@event), notice: "Event updated."
    elsif modal_frame_request? || native_app?
      render :edit, status: :unprocessable_content
    else
      @selected_event = @event
      @editing_event = true
      load_sidebar_events
      render :map, status: :unprocessable_entity
    end
  end

  # GET /events/:id/candidates - the ranked suggestion list with a score
  # breakdown per criterion (Scoring::Ranking), rendered into the same
  # "event_detail" frame the normal card lives in. Reached from "View
  # ranked suggestions" (unassigned), "Reassign" (assigned, mode=reassign,
  # the default), or "Add liaison" (assigned, mode=add) -
  # excludes whoever's currently assigned from the pool either way, since
  # neither reassigning to nor adding the incumbent makes sense.
  def candidates
    pool = Current.account.liaisons.active
    pool = pool.where.not(id: @event.liaisons.select(:id)) if @event.liaisons.any?

    @selected_event = @event
    @viewing_candidates = true
    @candidate_mode = params[:mode] == "add" ? "add" : "reassign"
    @ranking = Scoring::Ranking.new(@event, pool: pool)
    @weights = Current.account.scoring_weights.current
    return if native_app? # candidates.html+native.erb, a modal over the detail screen

    load_sidebar_events
    render :map
  end

  # One-click "Auto-assign": takes the top-ranked eligible liaison from the
  # scoring engine, no review step. Redirects with turbo_frame "_top" (see
  # the view) so the whole page - sidebar counts, map marker color, detail
  # panel - reflects the new assignment consistently, not just the frame.
  def auto_assign
    # Liaisons only (the ranking pool is account.liaisons.active), minus
    # any already on the event. With a non-liaison primary in place the
    # pick joins as secondary (assign_to!'s default) rather than taking
    # over the lead someone deliberately chose.
    pool = Current.account.liaisons.active.where.not(id: @event.active_assignments.filter_map(&:liaison_id))
    candidate = Scoring::Ranking.new(@event, pool: pool).best

    if candidate
      assignment = @event.assign_to!(candidate.liaison, by: Current.user, assignment_method: :auto,
                                                          score: candidate.score, score_breakdown: candidate.breakdown)
      AssignmentAnnouncement.new(assignment).deliver_later
      redirect_to event_path(@event)
    else
      redirect_to event_path(@event), alert: "No eligible liaison found for this event."
    end
  end

  # The "manual override" from the ranked list - a coordinator's specific
  # choice, whether or not it's the top-ranked candidate. Re-scores the
  # chosen liaison server-side rather than trusting a client-submitted
  # score, so the stored score_breakdown can't be tampered with.
  # mode=add keeps whoever's already assigned (co-staffing); anything else
  # replaces them, matching the "Reassign" link's behavior.
  def assign_candidate
    liaison = Current.account.liaisons.find(params[:liaison_id])
    adding = params[:mode] == "add" || @event.active_assignments.empty?
    if adding && @event.hosted_by?(liaison)
      return redirect_to event_path(@event), alert: "#{liaison.name} is already hosting this event."
    end

    candidate = Scoring::Ranking.new(@event, pool: Current.account.liaisons.where(id: liaison.id)).candidates.first
    replaced = adding ? [] : @event.active_assignments.to_a

    assignment =
      if adding
        @event.assign_to!(liaison, by: Current.user, assignment_method: :manual,
                                    score: candidate&.score, score_breakdown: candidate&.breakdown || {})
      else
        @event.reassign_to!(liaison, by: Current.user, assignment_method: :manual,
                                      score: candidate&.score, score_breakdown: candidate&.breakdown || {})
      end
    AssignmentAnnouncement.new(assignment).deliver_later
    HostRemovalNotice.new(replaced, by: Current.user).deliver_later

    # In the app the ranked list is a modal over the event: close it and
    # reload the event underneath rather than pushing the event again.
    refresh_or_redirect_to event_path(@event)
  end

  def unassign
    removed = @event.active_assignments.to_a
    @event.unassign!(by: Current.user)
    HostRemovalNotice.new(removed, by: Current.user).deliver_later
    redirect_to event_path(@event)
  end

  def complete
    @event.complete!(by: Current.user)
    redirect_to event_path(@event)
  end

  private

  def set_native_variant
    request.variant = :native if native_app? && !modal_frame_request?
  end

  # ?external_calendar_event_id= on new/create: converting a Google
  # Calendar event into an app event. new prefills the form from it;
  # create links the saved event to the same Google event (see
  # Event#adopt_external_calendar_event!) so Google doesn't get a duplicate.
  def external_calendar_event
    return if params[:external_calendar_event_id].blank?

    @external_calendar_event ||= Current.account.external_calendar_events.find(params[:external_calendar_event_id])
  end

  # { starts_at:, ends_at: } on the ?date= day (from clicking a day on the
  # calendar), or {} when there's no valid date. Times are wall-clock,
  # like every other event time in the app.
  def calendar_day_schedule
    date = Date.iso8601(params[:date].to_s)
    day = date.in_time_zone
    { starts_at: day.change(hour: CALENDAR_DAY_START_HOUR), ends_at: day.change(hour: CALENDAR_DAY_END_HOUR) }
  rescue Date::Error
    {}
  end

  # One transaction, so the single Google push queued on commit already
  # carries the adopted Google event id - no window for a duplicate insert.
  def save_event_adopting(external)
    Event.transaction do
      raise ActiveRecord::Rollback unless @event.save

      @event.adopt_external_calendar_event!(external) if external
      true
    end
  end

  def set_event
    @event = Current.account.events.includes(detail_includes).find(params[:id])
  end

  # Optional hosts picked on the new-event form: primary/secondary selects
  # (any account member - looked up within the account, since Assignment
  # doesn't check membership) and a liaison's "Assign this event to me".
  # Anyone picked twice is only added once (add_host! returns nil).
  def assign_requested_hosts!
    requested = { primary: params[:primary_host_id], secondary: params[:secondary_host_id] }
                .filter_map { |role, user_id| [ Current.account.users.find_by(id: user_id), role ] if user_id.present? }
    requested << [ Current.liaison, nil ] if params[:assign_to_me] == "1" && Current.liaison
    requested.filter_map { |assignee, role| assignee && @event.add_host!(assignee, by: Current.user, role: role) }
  end

  # Requester info is optional on the form - a coordinator entering an event
  # from a phone call or email thread may not have it handy. When left
  # blank, the event assumes its creator is the contact and their account
  # is the org, rather than blocking the save.
  def apply_requester_defaults!
    @event.requester_name = Current.user.name if @event.requester_name.blank?
    @event.requester_email = Current.user.email_address if @event.requester_email.blank?
    @event.requester_organization = Current.account.name if @event.requester_organization.blank?
  end

  def event_params
    params.require(:event).permit(
      :title, :event_type_id, :estimated_attendees, :audience,
      :starts_at, :ends_at, :prep_minutes, :teardown_minutes,
      :address, :venue_name, :city, :county, :state, :zip, :latitude, :longitude,
      :requester_organization, :requester_name, :requester_email, :requester_phone,
      :overnight_approved, :general_notes, :travel_date, :previous_event_id,
      photos: []
    )
  end

  # Materials aren't a Rails nested-attributes association here on purpose -
  # the catalog is a small, fixed list rendered as one checkbox + quantity
  # per MaterialItem regardless of whether this event already has a row for
  # it, so there's no stable "existing record index" for nested_attributes
  # to key off. Checked -> create/update the join row; unchecked -> remove
  # it, since that means "wasn't handed out" rather than "handed out zero."
  #
  # A row that's already on the event keeps its own checked state: hosts
  # tick items off from the event screen in the app
  # (Events::ChecklistItemsController), and saving this form mustn't
  # silently re-tick them.
  def sync_material_items!
    (params[:materials] || {}).each do |material_item_id, attrs|
      material = Current.account.material_items.find_by(id: material_item_id)
      next unless material

      if ActiveModel::Type::Boolean.new.cast(attrs[:checked])
        item = @event.event_material_items.find_or_initialize_by(material_item: material)
        item.quantity = attrs[:quantity].presence&.to_i || 1
        if item.new_record?
          item.checked = true
          item.checked_by = Current.user
          item.checked_at = Time.current
        end
        item.save!
      else
        @event.event_material_items.where(material_item: material).destroy_all
      end
    end
  end

  # The map only honors the filters its sidebar form shows (search, type,
  # liaison) - status and timeframe are table-only, so carrying them over
  # from the table via the view toggle can't silently hide map pins.
  def load_sidebar_events
    @filter = EventFilter.new(account: Current.account, params: params.slice(*EventFilter::SHARED_KEYS))
    scope = @filter.events

    @unassigned_events = scope.unassigned.order(:starts_at)
    @assigned_events = scope.assigned.order(:starts_at)
    @completed_events = scope.completed.order(starts_at: :desc)
    @liaisons = Current.account.liaisons.active.includes(:user).order(:region)
  end

  def detail_includes
    [ :liaisons, { active_assignments: [ :user, :liaison ] }, { event_material_items: :material_item },
     { notes: :author }, { activities: :actor }, { photos_attachments: :blob } ]
  end
end
