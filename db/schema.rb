# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_12_18_164715) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"
  enable_extension "postgis"

  create_table "account_memberships", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.datetime "created_at", null: false
    t.integer "role", default: 0, null: false
    t.datetime "updated_at", null: false
    t.bigint "user_id", null: false
    t.index ["account_id", "user_id"], name: "index_account_memberships_on_account_id_and_user_id", unique: true
    t.index ["account_id"], name: "index_account_memberships_on_account_id"
    t.index ["user_id"], name: "index_account_memberships_on_user_id"
  end

  create_table "accounts", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "name", null: false
    t.string "office_address"
    t.string "office_city"
    t.geography "office_location", limit: {srid: 4326, type: "st_point", geographic: true}
    t.string "office_state", default: "CA"
    t.string "office_zip"
    t.datetime "updated_at", null: false
  end

  create_table "action_push_native_devices", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "name"
    t.bigint "owner_id"
    t.string "owner_type"
    t.string "platform", null: false
    t.string "token", null: false
    t.datetime "updated_at", null: false
    t.index ["owner_type", "owner_id"], name: "index_action_push_native_devices_on_owner"
    t.index ["token"], name: "index_action_push_native_devices_on_token", unique: true
  end

  create_table "active_storage_attachments", force: :cascade do |t|
    t.bigint "blob_id", null: false
    t.datetime "created_at", null: false
    t.string "name", null: false
    t.bigint "record_id", null: false
    t.string "record_type", null: false
    t.index ["blob_id"], name: "index_active_storage_attachments_on_blob_id"
    t.index ["record_type", "record_id", "name", "blob_id"], name: "index_active_storage_attachments_uniqueness", unique: true
  end

  create_table "active_storage_blobs", force: :cascade do |t|
    t.bigint "byte_size", null: false
    t.string "checksum"
    t.string "content_type"
    t.datetime "created_at", null: false
    t.string "filename", null: false
    t.string "key", null: false
    t.text "metadata"
    t.string "service_name", null: false
    t.index ["key"], name: "index_active_storage_blobs_on_key", unique: true
  end

  create_table "active_storage_variant_records", force: :cascade do |t|
    t.bigint "blob_id", null: false
    t.string "variation_digest", null: false
    t.index ["blob_id", "variation_digest"], name: "index_active_storage_variant_records_uniqueness", unique: true
  end

  create_table "activities", force: :cascade do |t|
    t.string "action", null: false
    t.bigint "actor_id"
    t.datetime "created_at", null: false
    t.jsonb "meta", default: {}, null: false
    t.bigint "subject_id", null: false
    t.string "subject_type", null: false
    t.index ["actor_id"], name: "index_activities_on_actor_id"
    t.index ["subject_type", "subject_id", "created_at"], name: "index_activities_on_subject_type_and_subject_id_and_created_at"
    t.index ["subject_type", "subject_id"], name: "index_activities_on_subject"
  end

  create_table "assignment_rules", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.datetime "created_at", null: false
    t.boolean "enabled", default: true, null: false
    t.string "key", null: false
    t.decimal "threshold", precision: 8, scale: 2
    t.datetime "updated_at", null: false
    t.bigint "updated_by_id"
    t.index ["account_id", "key"], name: "index_assignment_rules_on_account_id_and_key", unique: true
    t.index ["account_id"], name: "index_assignment_rules_on_account_id"
    t.index ["updated_by_id"], name: "index_assignment_rules_on_updated_by_id"
  end

  create_table "assignment_settings", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "updated_by_id"
    t.integer "weekly_target", default: 2, null: false
    t.integer "work_weeks_per_year", default: 46, null: false
    t.index ["account_id"], name: "index_assignment_settings_on_account_id", unique: true
    t.index ["updated_by_id"], name: "index_assignment_settings_on_updated_by_id"
  end

  create_table "assignments", force: :cascade do |t|
    t.boolean "active", default: true, null: false
    t.bigint "assigned_by_id"
    t.integer "assignment_method", default: 0, null: false
    t.integer "assignment_status", default: 0, null: false
    t.datetime "created_at", null: false
    t.bigint "event_id", null: false
    t.bigint "liaison_id"
    t.datetime "reminder_sent_at"
    t.integer "role", default: 0, null: false
    t.decimal "score", precision: 6, scale: 2
    t.jsonb "score_breakdown", default: {}, null: false
    t.datetime "updated_at", null: false
    t.bigint "user_id", null: false
    t.index ["assigned_by_id"], name: "index_assignments_on_assigned_by_id"
    t.index ["event_id", "active"], name: "index_assignments_on_event_id_and_active"
    t.index ["event_id", "created_at"], name: "index_assignments_on_event_id_and_created_at"
    t.index ["event_id"], name: "index_assignments_on_event_id"
    t.index ["event_id"], name: "index_assignments_on_event_id_one_active_primary", unique: true, where: "((active = true) AND (role = 0))"
    t.index ["liaison_id", "active"], name: "index_assignments_on_liaison_id_and_active"
    t.index ["liaison_id"], name: "index_assignments_on_liaison_id"
    t.index ["user_id", "active"], name: "index_assignments_on_user_id_and_active"
    t.index ["user_id"], name: "index_assignments_on_user_id"
  end

  create_table "event_material_items", force: :cascade do |t|
    t.boolean "checked", default: false, null: false
    t.datetime "checked_at"
    t.bigint "checked_by_id"
    t.datetime "created_at", null: false
    t.bigint "event_id", null: false
    t.bigint "material_item_id", null: false
    t.integer "quantity", default: 1, null: false
    t.datetime "updated_at", null: false
    t.index ["checked_by_id"], name: "index_event_material_items_on_checked_by_id"
    t.index ["event_id", "material_item_id"], name: "index_event_material_items_on_event_and_material", unique: true
    t.index ["event_id"], name: "index_event_material_items_on_event_id"
    t.index ["material_item_id"], name: "index_event_material_items_on_material_item_id"
  end

  create_table "event_types", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.string "name", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "name"], name: "index_event_types_on_account_id_and_name", unique: true
    t.index ["account_id"], name: "index_event_types_on_account_id"
  end

  create_table "events", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "address"
    t.string "audience"
    t.string "city"
    t.string "county"
    t.datetime "created_at", null: false
    t.integer "drive_distance_meters"
    t.jsonb "drive_route_geometry"
    t.integer "drive_time_seconds"
    t.datetime "ends_at", null: false
    t.integer "estimated_attendees"
    t.bigint "event_type_id", null: false
    t.text "general_notes"
    t.string "google_event_id"
    t.datetime "google_synced_at"
    t.string "google_travel_event_id"
    t.geography "location", limit: {srid: 4326, type: "st_point", geographic: true}, null: false
    t.boolean "overnight_approved", default: false, null: false
    t.integer "prep_minutes", default: 30, null: false
    t.bigint "previous_event_id"
    t.string "requester_email"
    t.string "requester_name"
    t.string "requester_organization"
    t.string "requester_phone"
    t.integer "return_drive_distance_meters"
    t.jsonb "return_drive_route_geometry"
    t.integer "return_drive_time_seconds"
    t.integer "source", default: 2, null: false
    t.datetime "starts_at", null: false
    t.string "state", default: "CA"
    t.integer "status", default: 0, null: false
    t.integer "teardown_minutes", default: 30, null: false
    t.string "title", null: false
    t.date "travel_date"
    t.datetime "updated_at", null: false
    t.string "venue_name"
    t.string "zip"
    t.index ["account_id"], name: "index_events_on_account_id"
    t.index ["county"], name: "index_events_on_county"
    t.index ["event_type_id"], name: "index_events_on_event_type_id"
    t.index ["google_event_id"], name: "index_events_on_google_event_id", unique: true, where: "(google_event_id IS NOT NULL)"
    t.index ["location"], name: "index_events_on_location", using: :gist
    t.index ["previous_event_id"], name: "index_events_on_previous_event_id"
    t.index ["starts_at"], name: "index_events_on_starts_at"
    t.index ["status"], name: "index_events_on_status"
  end

  create_table "external_calendar_events", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.boolean "all_day", default: false, null: false
    t.datetime "created_at", null: false
    t.text "description"
    t.datetime "ends_at"
    t.string "google_event_id", null: false
    t.string "html_link"
    t.string "location"
    t.datetime "starts_at"
    t.string "status"
    t.string "title"
    t.datetime "updated_at", null: false
    t.index ["account_id", "google_event_id"], name: "idx_on_account_id_google_event_id_791f5267ac", unique: true
    t.index ["account_id", "starts_at"], name: "index_external_calendar_events_on_account_id_and_starts_at"
    t.index ["account_id"], name: "index_external_calendar_events_on_account_id"
  end

  create_table "google_calendar_connections", force: :cascade do |t|
    t.text "access_token"
    t.datetime "access_token_expires_at"
    t.bigint "account_id", null: false
    t.string "calendar_id"
    t.string "calendar_name"
    t.bigint "connected_by_id"
    t.datetime "created_at", null: false
    t.string "google_email"
    t.string "last_sync_error"
    t.datetime "last_synced_at"
    t.text "refresh_token"
    t.string "sync_token"
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_google_calendar_connections_on_account_id", unique: true
    t.index ["connected_by_id"], name: "index_google_calendar_connections_on_connected_by_id"
  end

  create_table "liaison_load_holds", force: :cascade do |t|
    t.boolean "block_weekends", default: false, null: false
    t.datetime "created_at", null: false
    t.bigint "created_by_id"
    t.date "ends_on", null: false
    t.bigint "liaison_id", null: false
    t.integer "max_drive_minutes"
    t.string "reason"
    t.datetime "updated_at", null: false
    t.index ["created_by_id"], name: "index_liaison_load_holds_on_created_by_id"
    t.index ["liaison_id", "ends_on"], name: "index_liaison_load_holds_on_liaison_id_and_ends_on"
    t.index ["liaison_id"], name: "index_liaison_load_holds_on_liaison_id"
  end

  create_table "liaison_time_offs", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.date "ends_on", null: false
    t.bigint "liaison_id", null: false
    t.string "reason"
    t.date "starts_on", null: false
    t.datetime "updated_at", null: false
    t.index ["liaison_id", "starts_on", "ends_on"], name: "idx_on_liaison_id_starts_on_ends_on_078e4f2a0a"
    t.index ["liaison_id"], name: "index_liaison_time_offs_on_liaison_id"
  end

  create_table "liaisons", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.boolean "active", default: true, null: false
    t.string "color", null: false
    t.datetime "created_at", null: false
    t.string "home_city"
    t.string "region"
    t.string "skills", default: [], null: false, array: true
    t.datetime "updated_at", null: false
    t.bigint "user_id", null: false
    t.index ["account_id", "color"], name: "index_liaisons_on_account_id_and_color", unique: true
    t.index ["account_id"], name: "index_liaisons_on_account_id"
    t.index ["user_id"], name: "index_liaisons_on_user_id", unique: true
  end

  create_table "material_items", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.boolean "active", default: true, null: false
    t.string "category"
    t.datetime "created_at", null: false
    t.string "name", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "name"], name: "index_material_items_on_account_id_and_name", unique: true
    t.index ["account_id"], name: "index_material_items_on_account_id"
  end

  create_table "notes", force: :cascade do |t|
    t.bigint "author_id", null: false
    t.text "body", null: false
    t.datetime "created_at", null: false
    t.bigint "event_id", null: false
    t.datetime "updated_at", null: false
    t.index ["author_id"], name: "index_notes_on_author_id"
    t.index ["event_id", "created_at"], name: "index_notes_on_event_id_and_created_at"
    t.index ["event_id"], name: "index_notes_on_event_id"
  end

  create_table "risk_thresholds", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.datetime "created_at", null: false
    t.boolean "enabled", default: true, null: false
    t.string "key", null: false
    t.decimal "multiplier", precision: 5, scale: 2, null: false
    t.datetime "updated_at", null: false
    t.bigint "updated_by_id"
    t.index ["account_id", "key"], name: "index_risk_thresholds_on_account_id_and_key", unique: true
    t.index ["account_id"], name: "index_risk_thresholds_on_account_id"
    t.index ["updated_by_id"], name: "index_risk_thresholds_on_updated_by_id"
  end

  create_table "scoring_weights", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.datetime "created_at", null: false
    t.string "criterion", null: false
    t.datetime "updated_at", null: false
    t.bigint "updated_by_id"
    t.decimal "weight", precision: 5, scale: 2, null: false
    t.index ["account_id", "criterion"], name: "index_scoring_weights_on_account_id_and_criterion", unique: true
    t.index ["account_id"], name: "index_scoring_weights_on_account_id"
    t.index ["updated_by_id"], name: "index_scoring_weights_on_updated_by_id"
  end

  create_table "sessions", force: :cascade do |t|
    t.bigint "account_id"
    t.datetime "created_at", null: false
    t.string "ip_address"
    t.datetime "updated_at", null: false
    t.string "user_agent"
    t.bigint "user_id", null: false
    t.index ["account_id"], name: "index_sessions_on_account_id"
    t.index ["user_id"], name: "index_sessions_on_user_id"
  end

  create_table "users", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "email_address", null: false
    t.string "job_title"
    t.string "name", null: false
    t.string "password_digest", null: false
    t.datetime "updated_at", null: false
    t.index ["email_address"], name: "index_users_on_email_address", unique: true
  end

  add_foreign_key "account_memberships", "accounts"
  add_foreign_key "account_memberships", "users"
  add_foreign_key "active_storage_attachments", "active_storage_blobs", column: "blob_id"
  add_foreign_key "active_storage_variant_records", "active_storage_blobs", column: "blob_id"
  add_foreign_key "activities", "users", column: "actor_id"
  add_foreign_key "assignment_rules", "accounts"
  add_foreign_key "assignment_rules", "users", column: "updated_by_id"
  add_foreign_key "assignment_settings", "accounts"
  add_foreign_key "assignment_settings", "users", column: "updated_by_id"
  add_foreign_key "assignments", "events"
  add_foreign_key "assignments", "liaisons"
  add_foreign_key "assignments", "users"
  add_foreign_key "assignments", "users", column: "assigned_by_id"
  add_foreign_key "event_material_items", "events"
  add_foreign_key "event_material_items", "material_items"
  add_foreign_key "event_material_items", "users", column: "checked_by_id"
  add_foreign_key "event_types", "accounts"
  add_foreign_key "events", "accounts"
  add_foreign_key "events", "event_types"
  add_foreign_key "events", "events", column: "previous_event_id", on_delete: :nullify
  add_foreign_key "external_calendar_events", "accounts"
  add_foreign_key "google_calendar_connections", "accounts"
  add_foreign_key "google_calendar_connections", "users", column: "connected_by_id"
  add_foreign_key "liaison_load_holds", "liaisons"
  add_foreign_key "liaison_load_holds", "users", column: "created_by_id"
  add_foreign_key "liaison_time_offs", "liaisons"
  add_foreign_key "liaisons", "accounts"
  add_foreign_key "liaisons", "users"
  add_foreign_key "material_items", "accounts"
  add_foreign_key "notes", "events"
  add_foreign_key "notes", "users", column: "author_id"
  add_foreign_key "risk_thresholds", "accounts"
  add_foreign_key "risk_thresholds", "users", column: "updated_by_id"
  add_foreign_key "scoring_weights", "accounts"
  add_foreign_key "scoring_weights", "users", column: "updated_by_id"
  add_foreign_key "sessions", "accounts"
  add_foreign_key "sessions", "users"
end
