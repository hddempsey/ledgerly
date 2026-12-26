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

ActiveRecord::Schema[8.1].define(version: 2026_12_26_000100) do
  create_table "account_groups", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.boolean "favorite", default: false, null: false
    t.json "member_ids", default: [], null: false
    t.string "name", null: false
    t.datetime "updated_at", null: false
    t.integer "user_id", null: false
    t.index ["user_id", "name"], name: "index_account_groups_on_user_id_and_name", unique: true
    t.index ["user_id"], name: "index_account_groups_on_user_id"
    t.index ["user_id"], name: "one_default_group", unique: true, where: "favorite = 1"
  end

  create_table "accounts", force: :cascade do |t|
    t.string "account_type", null: false
    t.decimal "available_balance", precision: 18, scale: 2
    t.datetime "created_at", null: false
    t.decimal "current_balance", precision: 18, scale: 2
    t.integer "institution_id"
    t.string "iso_currency_code"
    t.datetime "last_synced_at"
    t.decimal "limit_balance", precision: 18, scale: 2
    t.string "mask"
    t.string "name", null: false
    t.string "official_name"
    t.string "plaid_account_id", null: false
    t.integer "plaid_item_id", null: false
    t.string "status", default: "connected", null: false
    t.string "subtype"
    t.string "unofficial_currency_code"
    t.datetime "updated_at", null: false
    t.integer "user_id", null: false
    t.boolean "budgeted"
    t.index ["institution_id"], name: "index_accounts_on_institution_id"
    t.index ["plaid_item_id"], name: "index_accounts_on_plaid_item_id"
    t.index ["user_id", "plaid_account_id"], name: "index_accounts_on_user_id_and_plaid_account_id", unique: true
    t.index ["user_id"], name: "index_accounts_on_user_id"
  end

  create_table "balance_snapshots", force: :cascade do |t|
    t.integer "account_id", null: false
    t.decimal "balance", precision: 18, scale: 2, null: false
    t.datetime "created_at", null: false
    t.string "iso_currency_code"
    t.date "snapshot_date", null: false
    t.datetime "updated_at", null: false
    t.integer "user_id", null: false
    t.index ["account_id", "snapshot_date"], name: "index_balance_snapshots_on_account_id_and_snapshot_date", unique: true
    t.index ["account_id"], name: "index_balance_snapshots_on_account_id"
    t.index ["user_id"], name: "index_balance_snapshots_on_user_id"
  end

  create_table "growth_assumptions", force: :cascade do |t|
    t.integer "account_id", null: false
    t.decimal "annual_return_percent", precision: 7, scale: 3, default: "5.0", null: false
    t.datetime "created_at", null: false
    t.decimal "monthly_contribution", precision: 18, scale: 2, default: "0.0", null: false
    t.datetime "updated_at", null: false
    t.integer "user_id", null: false
    t.index ["account_id"], name: "index_growth_assumptions_on_account_id", unique: true
    t.index ["user_id"], name: "index_growth_assumptions_on_user_id"
  end

  create_table "holdings", force: :cascade do |t|
    t.integer "account_id", null: false
    t.decimal "cost_basis", precision: 18, scale: 2
    t.datetime "created_at", null: false
    t.decimal "institution_price", precision: 18, scale: 6
    t.decimal "institution_value", precision: 18, scale: 2
    t.string "iso_currency_code"
    t.decimal "quantity", precision: 24, scale: 8
    t.integer "security_id", null: false
    t.datetime "updated_at", null: false
    t.integer "user_id", null: false
    t.index ["account_id", "security_id"], name: "index_holdings_on_account_id_and_security_id", unique: true
    t.index ["account_id"], name: "index_holdings_on_account_id"
    t.index ["security_id"], name: "index_holdings_on_security_id"
    t.index ["user_id"], name: "index_holdings_on_user_id"
  end

  create_table "insight_runs", force: :cascade do |t|
    t.json "account_ids", default: [], null: false
    t.datetime "completed_at"
    t.text "context_preview"
    t.datetime "created_at", null: false
    t.date "date_from", null: false
    t.date "date_to", null: false
    t.string "error_message"
    t.text "result_markdown"
    t.datetime "sent_at"
    t.string "status", default: "draft", null: false
    t.integer "transaction_count", default: 0, null: false
    t.datetime "updated_at", null: false
    t.integer "user_id", null: false
    t.index ["user_id"], name: "index_insight_runs_on_user_id"
  end

  create_table "institutions", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "homepage_url"
    t.string "name", null: false
    t.string "plaid_institution_id", null: false
    t.string "primary_color"
    t.datetime "updated_at", null: false
    t.integer "user_id", null: false
    t.index ["user_id", "plaid_institution_id"], name: "index_institutions_on_user_id_and_plaid_institution_id", unique: true
    t.index ["user_id"], name: "index_institutions_on_user_id"
  end

  create_table "model_settings", force: :cascade do |t|
    t.text "api_key"
    t.string "base_url", default: "http://127.0.0.1:11434", null: false
    t.datetime "created_at", null: false
    t.string "model_identifier", default: "llama3.2", null: false
    t.string "provider_type", default: "ollama", null: false
    t.integer "timeout_seconds", default: 60, null: false
    t.datetime "updated_at", null: false
    t.integer "user_id", null: false
    t.index ["user_id"], name: "index_model_settings_on_user_id", unique: true
  end

  create_table "plaid_items", force: :cascade do |t|
    t.text "access_token", null: false
    t.string "consent_expiration_time"
    t.datetime "created_at", null: false
    t.integer "institution_id"
    t.string "last_error_code"
    t.string "last_error_message"
    t.datetime "last_successful_sync_at"
    t.datetime "last_synced_at"
    t.string "plaid_item_id", null: false
    t.text "products_json", default: "[]", null: false
    t.string "status", default: "connected", null: false
    t.text "transactions_cursor"
    t.datetime "updated_at", null: false
    t.integer "user_id", null: false
    t.index ["institution_id"], name: "index_plaid_items_on_institution_id"
    t.index ["user_id", "plaid_item_id"], name: "index_plaid_items_on_user_id_and_plaid_item_id", unique: true
    t.index ["user_id"], name: "index_plaid_items_on_user_id"
  end

  create_table "securities", force: :cascade do |t|
    t.decimal "close_price", precision: 18, scale: 6
    t.date "close_price_as_of"
    t.datetime "created_at", null: false
    t.string "iso_currency_code"
    t.string "name"
    t.string "plaid_security_id", null: false
    t.string "security_type"
    t.string "ticker_symbol"
    t.datetime "updated_at", null: false
    t.integer "user_id", null: false
    t.index ["user_id", "plaid_security_id"], name: "index_securities_on_user_id_and_plaid_security_id", unique: true
    t.index ["user_id"], name: "index_securities_on_user_id"
  end

  create_table "sessions", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.datetime "expires_at", null: false
    t.string "ip_address"
    t.datetime "last_seen_at", null: false
    t.datetime "updated_at", null: false
    t.string "user_agent"
    t.integer "user_id", null: false
    t.index ["user_id"], name: "index_sessions_on_user_id"
  end

  create_table "transactions", force: :cascade do |t|
    t.integer "account_id", null: false
    t.decimal "amount", precision: 18, scale: 2, null: false
    t.date "authorized_date"
    t.string "category"
    t.datetime "created_at", null: false
    t.string "investment_transaction_id"
    t.string "iso_currency_code"
    t.string "merchant_name"
    t.json "metadata", default: {}, null: false
    t.string "name", null: false
    t.string "original_description"
    t.boolean "pending", default: false, null: false
    t.string "pending_transaction_id"
    t.string "plaid_transaction_id"
    t.boolean "removed", default: false, null: false
    t.date "transaction_date", null: false
    t.string "transaction_kind", default: "banking", null: false
    t.string "unofficial_currency_code"
    t.datetime "updated_at", null: false
    t.integer "user_id", null: false
    t.index ["account_id"], name: "index_transactions_on_account_id"
    t.index ["user_id", "investment_transaction_id"], name: "index_transactions_on_user_id_and_investment_transaction_id", unique: true, where: "investment_transaction_id IS NOT NULL"
    t.index ["user_id", "plaid_transaction_id"], name: "index_transactions_on_user_id_and_plaid_transaction_id", unique: true, where: "plaid_transaction_id IS NOT NULL"
    t.index ["user_id", "transaction_date"], name: "index_transactions_on_user_id_and_transaction_date"
    t.index ["user_id"], name: "index_transactions_on_user_id"
  end

  create_table "users", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "email", null: false
    t.integer "failed_login_attempts", default: 0, null: false
    t.datetime "locked_until"
    t.string "password_digest", null: false
    t.datetime "setup_completed_at"
    t.datetime "updated_at", null: false
    t.text "spending_preferences"
    t.index "lower(email)", name: "index_users_on_lower_email", unique: true
  end

  add_foreign_key "account_groups", "users"
  add_foreign_key "accounts", "institutions"
  add_foreign_key "accounts", "plaid_items"
  add_foreign_key "accounts", "users"
  add_foreign_key "balance_snapshots", "accounts"
  add_foreign_key "balance_snapshots", "users"
  add_foreign_key "growth_assumptions", "accounts"
  add_foreign_key "growth_assumptions", "users"
  add_foreign_key "holdings", "accounts"
  add_foreign_key "holdings", "securities"
  add_foreign_key "holdings", "users"
  add_foreign_key "insight_runs", "users"
  add_foreign_key "institutions", "users"
  add_foreign_key "model_settings", "users"
  add_foreign_key "plaid_items", "institutions"
  add_foreign_key "plaid_items", "users"
  add_foreign_key "securities", "users"
  add_foreign_key "sessions", "users"
  add_foreign_key "transactions", "accounts"
  add_foreign_key "transactions", "users"
end
