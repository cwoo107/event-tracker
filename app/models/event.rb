class Event < ApplicationRecord
  include GoogleCalendarSyncable

  # How early a liaison is expected to arrive relative to the event's
  # start time - the arrival target Geocoding::DriveRoute solves backward
  # from when computing traffic-aware drive time/distance/route (see
  # #refresh_drive_time!). Independent of prep_minutes, which is about
  # setup time once already on site, not travel planning.
  DRIVE_ARRIVAL_BUFFER = 30.minutes

  # Attributes a drive leg (this event's or a chained neighbour's) is
  # computed from - see #saved_change_to_drive_inputs?.
  DRIVE_INPUT_ATTRIBUTES = %w[location starts_at ends_at teardown_minutes previous_event_id status].freeze

  enum :status, { unassigned: 0, assigned: 1, completed: 2, cancelled: 3 }, default: :unassigned
  enum :source, { public_form: 0, member_portal: 1, manual: 2 }, default: :manual

  belongs_to :account
  # Account-managed catalog (see EventType) - admins add/rename/retire
  # entries from the account settings screen, replacing what used to be
  # a fixed enum shared by every account.
  belongs_to :event_type

  # No liaison_id here: an event's current liaison(s) are its active
  # assignments. Almost always exactly one, but the co-staffing hard rule
  # (500+ attendees requires two) means it can't be a single FK.
  has_many :assignments, dependent: :destroy
  has_many :active_assignments, -> { where(active: true) }, class_name: "Assignment", inverse_of: :event
  # Liaison-backed hosts only (unchanged meaning - the scoring engine,
  # markers, and candidate pool all key off Liaison).
  has_many :liaisons, through: :active_assignments
  # Every active host, liaison-backed or a plain account member
  # (coordinator/admin) assigned directly. See Assignment#user.
  has_many :hosts, through: :active_assignments, source: :user
  has_many :event_material_items, dependent: :destroy
  has_many :material_items, through: :event_material_items
  has_many :notes, dependent: :destroy
  has_many :activities, as: :subject, dependent: :destroy
  # Event photos (see Events::PhotosController). :thumb for the detail
  # panel grid, :large for "view full size" - re-encoded, so HEIC from an
  # iPhone opens in every browser and a 12MP original isn't the download.
  PHOTO_CONTENT_TYPES = %w[image/jpeg image/png image/webp image/heic image/heif image/gif].freeze
  MAX_PHOTO_SIZE = 15.megabytes
  MAX_PHOTOS = 30
  has_many_attached :photos do |attachable|
    attachable.variant :thumb, resize_to_fill: [ 240, 240 ], preprocessed: true
    attachable.variant :large, resize_to_limit: [ 2048, 2048 ], format: :jpeg
  end
  validates :photos, attached_images: { content_types: PHOTO_CONTENT_TYPES, max_size: MAX_PHOTO_SIZE, max_count: MAX_PHOTOS }

  # Chained drives: this event's inbound drive starts from previous_event
  # rather than headquarters, and previous_event then has no return leg of
  # its own - the trip carries on here instead (see #refresh_drive_time!
  # and Trip). Captured before the :nullify below runs, so the former
  # neighbours can have their legs recomputed once this one is gone.
  before_destroy :remember_drive_neighbours, prepend: true
  after_destroy_commit :refresh_former_drive_neighbours
  belongs_to :previous_event, class_name: "Event", optional: true, inverse_of: :next_events
  has_many :next_events, class_name: "Event", foreign_key: :previous_event_id,
                         inverse_of: :previous_event, dependent: :nullify

  validates :title, :starts_at, :ends_at, :location, presence: true
  validates :prep_minutes, :teardown_minutes, numericality: { greater_than_or_equal_to: 0 }
  validate :ends_at_after_starts_at
  validate :previous_event_is_earlier_in_same_account
  validate :previous_event_not_already_continued, if: :rejoining_a_trip?
  validate :starts_before_continuing_events, if: -> { persisted? && will_save_change_to_starts_at? }
  before_validation :build_location_from_coordinates
  before_validation :clear_travel_date_unless_overnight

  # Virtual attributes for the intake form's geocoded coordinates (see the
  # #latitude/#longitude readers below, which derive from `location` once
  # it's built - these writers only exist to build it in the first place).
  attr_writer :latitude, :longitude

  scope :upcoming, -> { where("starts_at >= ?", Time.current).order(:starts_at) }
  scope :in_next_days, ->(days) { where(starts_at: Time.current..days.days.from_now) }
  scope :weekend, -> { where("EXTRACT(ISODOW FROM starts_at) IN (6, 7)") }
  scope :near, ->(point, meters) do
    where("ST_DWithin(location, ST_SetSRID(ST_MakePoint(?, ?), 4326)::geography, ?)", point.x, point.y, meters)
  end
  scope :in_week_of, ->(date) do
    week_start = date.to_date.beginning_of_week
    where(starts_at: week_start.beginning_of_day..(week_start + 6.days).end_of_day)
  end
  # events that should count toward a liaison's load/pacing figures -
  # excludes unassigned (not yet committed) and cancelled events
  scope :counted_toward_load, -> { where(status: [ :assigned, :completed ]) }

  def duration_minutes
    ((ends_at - starts_at) / 60).round
  end

  def prep_starts_at
    starts_at - prep_minutes.minutes
  end

  def teardown_ends_at
    ends_at + teardown_minutes.minutes
  end

  # The full on-site commitment, prep through teardown - what a liaison's
  # day actually looks like, not just the advertised event window.
  def on_site_window
    prep_starts_at..teardown_ends_at
  end

  def weekend?
    starts_at.saturday? || starts_at.sunday?
  end

  def start_hour
    starts_at.hour
  end

  def latitude
    location&.y
  end

  def longitude
    location&.x
  end

  def drive_time_minutes
    drive_time_seconds && (drive_time_seconds / 60.0).round
  end

  def drive_distance_miles
    drive_distance_meters && (drive_distance_meters / 1609.344).round(1)
  end

  # The return leg, from this event back to headquarters. drive_* above is
  # the inbound leg (from HQ, or from previous_event when chained).
  def return_drive_time_minutes
    return_drive_time_seconds && (return_drive_time_seconds / 60.0).round
  end

  def return_drive_distance_miles
    return_drive_distance_meters && (return_drive_distance_meters / 1609.344).round(1)
  end

  # Inbound + return. nil only when neither leg has been calculated; a
  # missing leg counts as zero otherwise.
  def total_drive_distance_miles
    return if drive_distance_meters.nil? && return_drive_distance_meters.nil?

    ((drive_distance_meters.to_i + return_drive_distance_meters.to_i) / 1609.344).round(1)
  end

  def total_drive_time_minutes
    return if drive_time_seconds.nil? && return_drive_time_seconds.nil?

    ((drive_time_seconds.to_i + return_drive_time_seconds.to_i) / 60.0).round
  end

  # The single longest leg of driving this event involves (inbound or
  # return) - "how far out is this event", independent of chaining. A
  # chained event's inbound leg can be short (from the event before it)
  # while its return to HQ is long, and vice versa, so neither leg alone
  # answers that. Used for long-haul and same-day/overnight thresholds.
  def longest_leg_drive_minutes
    [ drive_time_minutes, return_drive_time_minutes ].compact.max
  end

  def longest_leg_distance_miles
    [ drive_distance_miles, return_drive_distance_miles ].compact.max
  end

  # Where the inbound leg starts: the previous event in a chain, unless
  # that event has been cancelled, in which case the drive is from HQ.
  def drive_origin_event
    previous_event unless previous_event&.cancelled?
  end

  # The event the trip continues to after this one (the earliest
  # non-cancelled next event), or nil when this event drives back to HQ.
  # Reads the next_events collection so it can be preloaded.
  def continuing_event
    next_events.reject(&:cancelled?).min_by(&:starts_at)
  end

  def returns_to_headquarters?
    continuing_event.nil?
  end

  def drive_origin_location
    drive_origin_event ? drive_origin_event.location : account.office_location
  end

  def drive_origin_name
    drive_origin_event ? drive_origin_event.title : "Headquarters"
  end

  # The whole HQ -> event(s) -> HQ trip this event is part of.
  def trip
    Trip.new(self)
  end

  # Ids of every event whose legs may have changed after this event was
  # created or saved: itself, its previous event before and after the
  # save (gaining or losing a return leg), and any events chained after
  # it (their inbound leg starts here). Each is refreshed independently
  # by RefreshDriveTimeJob - a leg only depends on its immediate
  # neighbours, so this never needs to walk the whole chain.
  def drive_refresh_event_ids
    previous_ids = saved_change_to_previous_event_id || [ previous_event_id ]
    ([ id ] + previous_ids + next_events.pluck(:id)).compact.uniq
  end

  # Queues RefreshDriveTimeJob for this event and every neighbour whose
  # legs the last create/save may have changed. Called explicitly by
  # whoever saved (EventsController, a Google Calendar pull) rather than
  # from a callback - see #refresh_drive_time!.
  def refresh_drive_times_later
    drive_refresh_event_ids.each { |event_id| RefreshDriveTimeJob.perform_later(event_id) }
  end

  # Did the last save change anything a drive leg depends on?
  def saved_change_to_drive_inputs?
    DRIVE_INPUT_ATTRIBUTES.any? { |attribute| saved_change_to_attribute?(attribute) }
  end

  # Events this one could be driving on from, for the form's "Driving
  # from" select: same-day events starting earlier once a start time is
  # known, otherwise (a new form with no date yet) upcoming events in the
  # next DRIVE_ORIGIN_LOOKAHEAD. The model validation is the real check;
  # the current previous_event is always included so editing never drops it.
  DRIVE_ORIGIN_LOOKAHEAD = 60.days

  def drive_origin_candidates
    scope = account.events.where.not(status: :cancelled)
    scope = scope.where.not(id: id) if persisted?
    scope =
      if starts_at
        scope.where(starts_at: starts_at.beginning_of_day...starts_at)
      else
        scope.where(starts_at: Time.current.beginning_of_day..DRIVE_ORIGIN_LOOKAHEAD.from_now)
      end
    scope = scope.or(account.events.where(id: previous_event_id)) if previous_event_id
    scope.order(:starts_at).limit(100)
  end

  def travel_day?
    overnight_approved? && travel_date.present?
  end

  def travel_day_title
    host = primary_host
    host ? "#{host.name} travel to #{title}" : "Travel to #{title}"
  end

  # Plain Google Maps driving-directions link for the reminder email - a
  # liaison needs turn-by-turn directions in their pocket on the day of,
  # not the Mapbox route geometry the map view draws (see DriveRoute).
  # Origin is where the inbound leg starts (the previous event in a
  # chain, else the account's office) when known, so the link opens
  # already routed; Google Maps falls back to the visitor's current
  # location when origin is omitted.
  def google_maps_directions_url
    return unless latitude && longitude

    params = { api: 1, destination: "#{latitude},#{longitude}", travelmode: "driving" }
    origin = drive_origin_location
    params[:origin] = "#{origin.y},#{origin.x}" if origin

    "https://www.google.com/maps/dir/?#{params.to_query}"
  end

  # Recomputes and persists both drive legs via Mapbox, including route
  # geometry so the map can draw the driving line without calling Mapbox
  # on every view:
  #   inbound - from #drive_origin_location (HQ, or the previous event in
  #             a chain) to here, arriving DRIVE_ARRIVAL_BUFFER before
  #             starts_at, under predicted traffic.
  #   return  - from here back to HQ, departing when teardown ends - but
  #             only when this event #returns_to_headquarters?. When a
  #             later event chains from this one, the return leg is
  #             cleared: that event's inbound leg carries the trip on, so
  #             HQ -> E1 -> E2 -> HQ sums with no double counting.
  # Only reads its immediate neighbours, so it's idempotent and safe to
  # run for each affected event independently (see
  # #drive_refresh_event_ids). Deliberately not an after_save callback -
  # it's enqueued via RefreshDriveTimeJob from EventsController, so every
  # other way an Event gets created (factories, specs, seeds) stays fast
  # and offline. A leg Mapbox can't route (or an account with no office
  # location yet) is left unchanged - see Geocoding::DriveRoute.
  def refresh_drive_time!
    return if cancelled? || location.nil? || account.office_location.nil?

    refresh_inbound_leg!
    refresh_return_leg!
  end

  # When a liaison would actually need to leave this leg's origin / get
  # to the next stop, from this event's own legs: departure is prep start
  # minus the inbound leg (from HQ, or from the previous event when
  # chained), return is teardown end plus the return leg (zero when the
  # trip continues to another event). For the start and end of the whole
  # day out, see Trip#departure_time / Trip#return_time. Doesn't handle a
  # drive that would push past midnight - a v1 simplification.
  def implied_departure_time
    prep_starts_at - (drive_time_minutes || 0).minutes
  end

  def implied_return_time
    teardown_ends_at + (return_drive_time_minutes || 0).minutes
  end

  def reference_code
    "EV-#{1000 + id}"
  end

  # Advisory helpers reflecting the co-staffing hard rule - enforcement
  # belongs to the scoring engine, these just expose the current state.
  def requires_second_liaison?
    estimated_attendees.to_i > (account.assignment_rules.threshold_for("co_staffing_attendee_threshold") || 500)
  end

  # Counts every active host, not only liaisons. Uses #size so a
  # preloaded active_assignments collection doesn't trigger a query.
  def co_staffed?
    active_assignments.size > 1
  end

  def fully_staffed?
    active_assignments.any? && (!requires_second_liaison? || co_staffed?)
  end

  # Reads through the (preloadable) active_assignments collection rather
  # than issuing a query per call - preload active_assignments: :user in
  # lists to avoid N+1s.
  def primary_assignment
    active_assignments.detect(&:role_primary?)
  end

  def secondary_assignments
    active_assignments.select(&:role_secondary?)
  end

  def primary_host
    primary_assignment&.user
  end

  # The assignment that represents "who's on this event" wherever only one
  # host is shown (markers, row labels): the primary, falling back to any
  # active host so a primary-less event never reads as unassigned.
  def lead_assignment
    primary_assignment || active_assignments.min_by { |a| [ a.created_at, a.id ] }
  end

  # Active assignments in display order: primary first, then secondaries
  # in the order they were added.
  def host_assignments
    active_assignments.sort_by { |a| [ a.role_primary? ? 0 : 1, a.created_at, a.id ] }
  end

  # Is this Liaison or User already an active host here?
  def hosted_by?(assignee)
    user_id = host_user_for(assignee).id
    active_assignments.any? { |a| a.user_id == user_id }
  end

  # The manual host picker's entry point (any account member, liaison or
  # not). Returns nil, changing nothing, when they're already hosting.
  # A secondary requested while there's no primary becomes the primary -
  # an event's first host always leads it.
  def add_host!(assignee, by:, role: nil)
    return if hosted_by?(assignee)

    role = :primary if primary_assignment.nil?
    assign_to!(assignee, by: by, role: role)
  end

  # Role swap: the given active assignment becomes primary and the current
  # primary (if any) drops to secondary. Demotes first - the partial unique
  # index allows only one active primary per event.
  def promote_to_primary!(assignment, by:)
    return assignment if assignment.role_primary?

    transaction do
      demote_primary!
      assignment.update!(role: :primary)
      active_assignments.reset
      activities.create!(actor: by, action: "changed primary host", meta: host_meta(assignment))
    end
    assignment
  end

  # Adds a host to the event's active assignment set (a second call adds
  # a co-host rather than replacing the first - use reassign_to! for the
  # common "swap the host" case). `assignee` is a Liaison or a User; a
  # User with a Liaison profile in this account is assigned via that
  # Liaison so event.liaisons/scoring still see them.
  #
  # role: defaults to :primary when the event has no active primary,
  # otherwise :secondary. Assigning a new :primary while one exists
  # DEMOTES the current primary to :secondary - they stay on the event,
  # since assign_to! only ever adds; use reassign_to!(role: :primary) to
  # replace the primary outright.
  def assign_to!(assignee, by:, role: nil, assignment_method: :manual, score: nil, score_breakdown: {})
    transaction do
      role = (role || (primary_assignment ? :secondary : :primary)).to_sym
      demote_primary! if role == :primary

      assignment = assignments.create!(
        **assignee_attributes(assignee), role: role,
        assigned_by: by, assignment_method: assignment_method,
        score: score, score_breakdown: score_breakdown, active: true
      )
      active_assignments.reset
      update!(status: :assigned)
      activities.create!(
        actor: by, action: "assigned",
        meta: host_meta(assignment).merge(role: role.to_s, assignment_method: assignment_method.to_s)
      )
      assignment
    end
  end

  # Deactivates one host's assignment, or all of them if none is given.
  # `liaison:` (kept for existing callers) and `host:` both accept a
  # Liaison or a User. If the primary is removed and secondaries remain,
  # the earliest-assigned secondary is promoted to primary.
  def unassign!(by:, liaison: nil, host: nil)
    assignee = host || liaison

    transaction do
      scope = assignments.where(active: true)
      scope = scope.where(user_id: host_user_for(assignee).id) if assignee
      removed = scope.to_a
      removed.each { |assignment| assignment.update!(active: false) }
      active_assignments.reset

      promote_earliest_secondary! unless primary_assignment
      update!(status: :unassigned) if assignments.where(active: true).none?

      meta =
        if removed.first && assignee then host_meta(removed.first)
        elsif assignee then { liaison_id: (assignee.id if assignee.is_a?(Liaison)), user_id: host_user_for(assignee).id }.compact
        else {}
        end
      activities.create!(actor: by, action: "unassigned", meta: meta)
    end
  end

  # The "Reassign" action: with no role, replaces every active host with
  # the new one (who becomes primary), atomically. With role: :primary or
  # :secondary, replaces only the hosts currently in that role and assigns
  # the new one in that role, leaving the other role untouched.
  def reassign_to!(new_assignee, by:, role: nil, assignment_method: :manual, score: nil, score_breakdown: {})
    transaction do
      replaced = role ? active_assignments.select { |a| a.role == role.to_s } : active_assignments.to_a
      replaced.each { |assignment| unassign!(by: by, host: assignment.user) }
      assign_to!(new_assignee, by: by, role: role || :primary, assignment_method: assignment_method,
                               score: score, score_breakdown: score_breakdown)
    end
  end

  # Appends to the existing photos rather than replacing them - plain
  # `photos = [...]` assignment replaces the whole set. Accepts uploaded
  # files or direct-upload signed blob ids; blanks (the hidden "" a
  # multiple file field sends) are dropped. Doesn't save - the caller
  # does, so the photo validations run with everything else.
  def add_photos(new_photos)
    new_photos = Array(new_photos).compact_blank
    self.photos = photos.blobs + new_photos if new_photos.any?
  end

  def complete!(by:)
    update!(status: :completed)
    activities.create!(actor: by, action: "completed")
  end

  private

  def build_location_from_coordinates
    return if @latitude.blank? || @longitude.blank?

    self.location = RGeo::Geographic.spherical_factory(srid: 4326).point(@longitude.to_f, @latitude.to_f)
  end

  def assignee_attributes(assignee)
    case assignee
    when Liaison then { liaison: assignee }
    when User
      liaison = assignee.liaisons.find_by(account_id: account_id)
      liaison ? { liaison: liaison } : { user: assignee }
    else raise ArgumentError, "assignee must be a Liaison or a User, got #{assignee.class}"
    end
  end

  def host_user_for(assignee)
    assignee.is_a?(Liaison) ? assignee.user : assignee
  end

  def host_meta(assignment)
    { liaison_id: assignment.liaison_id, user_id: assignment.user_id }.compact
  end

  def demote_primary!
    primary_assignment&.update!(role: :secondary)
    active_assignments.reset
  end

  def promote_earliest_secondary!
    secondary_assignments.min_by { |a| [ a.created_at, a.id ] }&.update!(role: :primary)
    active_assignments.reset
  end

  def clear_travel_date_unless_overnight
    self.travel_date = nil unless overnight_approved?
  end

  def previous_event_is_earlier_in_same_account
    return unless previous_event

    if previous_event == self || (persisted? && previous_event_id == id)
      errors.add(:previous_event, "can't be this event")
    elsif previous_event.account_id != account_id
      errors.add(:previous_event, "must belong to the same account")
    elsif starts_at && previous_event.starts_at && previous_event.starts_at >= starts_at
      errors.add(:previous_event, "must start before this event")
    end
  end

  # A trip is a single line, HQ -> E1 -> E2 -> HQ: an event can only drive
  # on to one next event, or legs would be double counted.
  def previous_event_not_already_continued
    return unless previous_event

    other = previous_event.next_events.where.not(id: id).where.not(status: :cancelled).first
    errors.add(:previous_event, "already continues to #{other.title}") if other
  end

  # Re-check the "one continuation" rule whenever this event (re)joins a
  # trip: a new previous_event, or un-cancelling one that kept its link.
  def rejoining_a_trip?
    !cancelled? && (will_save_change_to_previous_event_id? || will_save_change_to_status?)
  end

  # The other half of previous_event_is_earlier_in_same_account: moving
  # this event to start at or after an event chained after it would make
  # the chain run backward in time - and leave room for a cycle
  # (A.previous = B, B.previous = A).
  def starts_before_continuing_events
    return if starts_at.nil?

    later = next_events.where(starts_at: ..starts_at).order(:starts_at).first
    errors.add(:starts_at, "must be before #{later.title}, which continues from this event") if later
  end

  def refresh_inbound_leg!
    origin = drive_origin_location
    return if origin.nil? || starts_at.nil?

    route = Geocoding::DriveRoute.new(origin: origin, destination: location, arrive_by: starts_at - DRIVE_ARRIVAL_BUFFER)
    return unless route.found?

    update_columns(drive_distance_meters: route.distance_meters, drive_time_seconds: route.duration_seconds,
                   drive_route_geometry: route.geometry)
  end

  def refresh_return_leg!
    unless returns_to_headquarters?
      update_columns(return_drive_distance_meters: nil, return_drive_time_seconds: nil, return_drive_route_geometry: nil)
      return
    end
    return if ends_at.nil?

    route = Geocoding::DriveRoute.new(origin: location, destination: account.office_location, depart_at: teardown_ends_at)
    return unless route.found?

    update_columns(return_drive_distance_meters: route.distance_meters, return_drive_time_seconds: route.duration_seconds,
                   return_drive_route_geometry: route.geometry)
  end

  def remember_drive_neighbours
    @former_drive_neighbour_ids = ([ previous_event_id ] + next_events.pluck(:id)).compact
  end

  def refresh_former_drive_neighbours
    Array(@former_drive_neighbour_ids).each { |event_id| RefreshDriveTimeJob.perform_later(event_id) }
  end

  def ends_at_after_starts_at
    return if starts_at.blank? || ends_at.blank?

    errors.add(:ends_at, "must be after the start time") if ends_at <= starts_at
  end
end
