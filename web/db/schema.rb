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

ActiveRecord::Schema[8.1].define(version: 2027_01_01_120300) do
  create_table "accounts", force: :cascade do |t|
    t.string "email", null: false
    t.string "name"
    t.string "webauthn_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "admin", default: false, null: false
    t.datetime "host_invited_at"
    t.boolean "hosted_a_game", default: false, null: false
    t.index ["email"], name: "index_accounts_on_email", unique: true
    t.index ["webauthn_id"], name: "index_accounts_on_webauthn_id", unique: true
    t.check_constraint "email = lower(email) AND email NOT GLOB '*[^ -~]*'", name: "accounts_email_is_lowercase"
    t.check_constraint "name IS NULL OR length(name) BETWEEN 1 AND 40", name: "accounts_name_is_none_or_1_to_40"
  end

  create_table "board_flags", force: :cascade do |t|
    t.integer "phase_id", null: false
    t.integer "seat_id", null: false
    t.string "note", limit: 140
    t.datetime "cleared_at"
    t.string "cleared_by"
    t.datetime "created_at", null: false
    t.index ["phase_id"], name: "index_board_flags_on_phase_id"
    t.index ["seat_id", "phase_id"], name: "index_board_flags_one_open", unique: true, where: "cleared_at IS NULL"
    t.index ["seat_id"], name: "index_board_flags_on_seat_id"
    t.check_constraint "(cleared_at IS NULL) = (cleared_by IS NULL)", name: "board_flags_whole_ending"
    t.check_constraint "cleared_by IS NULL OR cleared_by IN ('edit', 'dismissed')", name: "board_flags_known_ending"
    t.check_constraint "note IS NULL OR length(note) <= 140", name: "board_flags_note_is_one_short_line"
  end

  create_table "deletion_codes", force: :cascade do |t|
    t.integer "account_id", null: false
    t.string "code_digest", null: false
    t.datetime "expires_at", null: false
    t.integer "failed_attempts", default: 0, null: false
    t.datetime "created_at", null: false
    t.index ["account_id"], name: "index_deletion_codes_on_account_id"
  end

  create_table "draws", force: :cascade do |t|
    t.integer "phase_id", null: false
    t.integer "reopenings_before", null: false
    t.json "discarded", null: false
    t.text "position", null: false
    t.datetime "created_at", null: false
    t.index ["phase_id"], name: "index_draws_on_phase_id"
  end

  create_table "games", force: :cascade do |t|
    t.string "public_id", null: false
    t.string "host_token_digest"
    t.string "join_code", limit: 6, null: false
    t.datetime "joining_closed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "name"
    t.integer "host_account_id"
    t.datetime "retired_at"
    t.boolean "host_by_handover", default: false, null: false
    t.index ["host_account_id"], name: "index_games_on_host_account_id"
    t.index ["host_token_digest"], name: "index_games_on_host_token_digest", unique: true
    t.index ["join_code"], name: "index_games_on_join_code_while_open", unique: true, where: "joining_closed_at IS NULL"
    t.index ["public_id"], name: "index_games_on_public_id", unique: true
    t.check_constraint "host_account_id IS NULL OR host_token_digest IS NULL", name: "games_have_no_link_beside_a_host"
    t.check_constraint "name IS NULL OR length(name) BETWEEN 1 AND 40", name: "games_name_is_none_or_1_to_40"
  end

  create_table "handovers", force: :cascade do |t|
    t.integer "seat_id", null: false
    t.datetime "created_at", null: false
    t.index ["seat_id"], name: "index_handovers_on_seat_id"
  end

  create_table "invitations", force: :cascade do |t|
    t.string "token_digest", null: false
    t.string "email"
    t.integer "sent_by_id"
    t.integer "redeemed_by_id"
    t.datetime "expires_at", null: false
    t.datetime "redeemed_at"
    t.datetime "revoked_at"
    t.datetime "created_at", null: false
    t.index ["redeemed_by_id"], name: "index_invitations_on_redeemed_by_id"
    t.index ["sent_by_id"], name: "index_invitations_on_sent_by_id"
    t.index ["token_digest"], name: "index_invitations_on_token_digest", unique: true
    t.check_constraint "(redeemed_at IS NULL) = (redeemed_by_id IS NULL)", name: "invitations_whole_redemption"
    t.check_constraint "redeemed_at IS NULL OR revoked_at IS NULL", name: "invitations_one_ending"
  end

  create_table "passkey_challenges", force: :cascade do |t|
    t.string "nonce_digest", null: false
    t.string "purpose", null: false
    t.integer "account_id"
    t.string "challenge", null: false
    t.datetime "expires_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["nonce_digest"], name: "index_passkey_challenges_on_nonce_digest", unique: true
  end

  create_table "passkeys", force: :cascade do |t|
    t.integer "account_id", null: false
    t.string "external_id", null: false
    t.text "public_key", null: false
    t.integer "sign_count", default: 0, null: false
    t.string "label", null: false
    t.datetime "last_used_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_passkeys_on_account_id"
    t.index ["external_id"], name: "index_passkeys_on_external_id", unique: true
    t.check_constraint "length(label) BETWEEN 1 AND 40", name: "passkeys_label_is_1_to_40"
  end

  create_table "phases", force: :cascade do |t|
    t.integer "game_id", null: false
    t.integer "number", null: false
    t.text "position", null: false
    t.text "adjudication"
    t.datetime "revealed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["game_id", "number"], name: "index_phases_on_game_id_and_number", unique: true
    t.index ["game_id"], name: "index_phases_on_game_id_while_open", unique: true, where: "revealed_at IS NULL"
    t.check_constraint "(revealed_at IS NULL) = (adjudication IS NULL)", name: "phases_reveal_is_all_or_nothing"
  end

  create_table "position_edits", force: :cascade do |t|
    t.integer "phase_id", null: false
    t.json "detail", null: false
    t.datetime "created_at", null: false
    t.index ["phase_id"], name: "index_position_edits_on_phase_id"
  end

  create_table "reissues", force: :cascade do |t|
    t.integer "phase_id", null: false
    t.integer "seat_id", null: false
    t.datetime "created_at", null: false
    t.index ["phase_id"], name: "index_reissues_on_phase_id"
    t.index ["seat_id"], name: "index_reissues_on_seat_id"
  end

  create_table "reopenings", force: :cascade do |t|
    t.integer "phase_id", null: false
    t.text "results", null: false
    t.text "position", null: false
    t.datetime "revealed_at", null: false
    t.json "discarded", null: false
    t.datetime "created_at", null: false
    t.index ["phase_id"], name: "index_reopenings_on_phase_id"
  end

  create_table "saved_orders", force: :cascade do |t|
    t.integer "phase_id", null: false
    t.integer "seat_id", null: false
    t.string "province", null: false
    t.text "content", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["phase_id", "seat_id", "province"], name: "index_saved_orders_on_phase_id_and_seat_id_and_province", unique: true
    t.index ["seat_id"], name: "index_saved_orders_on_seat_id"
  end

  create_table "seats", force: :cascade do |t|
    t.integer "game_id", null: false
    t.string "power", null: false
    t.string "token_digest"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "held_since"
    t.integer "account_id"
    t.index ["account_id"], name: "index_seats_on_account_id"
    t.index ["game_id", "account_id"], name: "index_seats_one_account_per_game", unique: true, where: "account_id IS NOT NULL"
    t.index ["game_id", "power"], name: "index_seats_on_game_id_and_power", unique: true
    t.index ["token_digest"], name: "index_seats_on_token_digest", unique: true
    t.check_constraint "(token_digest IS NULL) = (held_since IS NULL)", name: "seats_token_with_held_since"
  end

  create_table "sessions", force: :cascade do |t|
    t.integer "account_id", null: false
    t.string "token_digest", null: false
    t.datetime "last_seen_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_sessions_on_account_id"
    t.index ["token_digest"], name: "index_sessions_on_token_digest", unique: true
  end

  create_table "sign_in_links", force: :cascade do |t|
    t.string "email", null: false
    t.string "token_digest"
    t.string "code_digest"
    t.datetime "expires_at", null: false
    t.datetime "consumed_at"
    t.integer "failed_attempts", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["email", "created_at"], name: "index_sign_in_links_on_email_and_created_at"
    t.index ["token_digest"], name: "index_sign_in_links_on_token_digest", unique: true
  end

  create_table "step_ins", force: :cascade do |t|
    t.integer "phase_id", null: false
    t.integer "seat_id", null: false
    t.datetime "created_at", null: false
    t.index ["phase_id"], name: "index_step_ins_on_phase_id"
    t.index ["seat_id"], name: "index_step_ins_on_seat_id"
  end

  create_table "submissions", force: :cascade do |t|
    t.integer "phase_id", null: false
    t.integer "seat_id", null: false
    t.datetime "created_at", null: false
    t.index ["phase_id", "seat_id"], name: "index_submissions_on_phase_id_and_seat_id", unique: true
    t.index ["seat_id"], name: "index_submissions_on_seat_id"
  end

  add_foreign_key "board_flags", "phases"
  add_foreign_key "board_flags", "seats"
  add_foreign_key "deletion_codes", "accounts", on_delete: :cascade
  add_foreign_key "draws", "phases"
  add_foreign_key "games", "accounts", column: "host_account_id"
  add_foreign_key "handovers", "seats"
  add_foreign_key "invitations", "accounts", column: "redeemed_by_id"
  add_foreign_key "invitations", "accounts", column: "sent_by_id"
  add_foreign_key "passkeys", "accounts", on_delete: :cascade
  add_foreign_key "phases", "games"
  add_foreign_key "position_edits", "phases"
  add_foreign_key "reissues", "phases"
  add_foreign_key "reissues", "seats"
  add_foreign_key "reopenings", "phases"
  add_foreign_key "saved_orders", "phases"
  add_foreign_key "saved_orders", "seats"
  add_foreign_key "seats", "accounts"
  add_foreign_key "seats", "games"
  add_foreign_key "sessions", "accounts", on_delete: :cascade
  add_foreign_key "step_ins", "phases"
  add_foreign_key "step_ins", "seats"
  add_foreign_key "submissions", "phases"
  add_foreign_key "submissions", "seats"
end
