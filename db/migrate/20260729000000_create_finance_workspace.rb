class CreateFinanceWorkspace < ActiveRecord::Migration[8.1]
  def change
    create_table :users do |t|
      t.string :email, null: false
      t.string :password_digest, null: false
      t.datetime :setup_completed_at
      t.timestamps
    end
    add_index :users, "lower(email)", unique: true

    create_table :sessions do |t|
      t.references :user, null: false, foreign_key: true
      t.string :ip_address
      t.string :user_agent
      t.datetime :last_seen_at, null: false
      t.datetime :expires_at, null: false
      t.timestamps
    end

    create_table :institutions do |t|
      t.references :user, null: false, foreign_key: true
      t.string :plaid_institution_id, null: false
      t.string :name, null: false
      t.string :homepage_url
      t.string :primary_color
      t.timestamps
    end
    add_index :institutions, %i[user_id plaid_institution_id], unique: true

    create_table :plaid_items do |t|
      t.references :user, null: false, foreign_key: true
      t.references :institution, foreign_key: true
      t.string :plaid_item_id, null: false
      t.text :access_token, null: false
      t.text :products_json, null: false, default: "[]"
      t.text :transactions_cursor
      t.string :status, null: false, default: "connected"
      t.string :consent_expiration_time
      t.string :last_error_code
      t.string :last_error_message
      t.datetime :last_synced_at
      t.datetime :last_successful_sync_at
      t.timestamps
    end
    add_index :plaid_items, %i[user_id plaid_item_id], unique: true

    create_table :accounts do |t|
      t.references :user, null: false, foreign_key: true
      t.references :plaid_item, null: false, foreign_key: true
      t.references :institution, foreign_key: true
      t.string :plaid_account_id, null: false
      t.string :name, null: false
      t.string :official_name
      t.string :account_type, null: false
      t.string :subtype
      t.string :mask
      t.decimal :current_balance, precision: 18, scale: 2
      t.decimal :available_balance, precision: 18, scale: 2
      t.decimal :limit_balance, precision: 18, scale: 2
      t.string :iso_currency_code
      t.string :unofficial_currency_code
      t.datetime :last_synced_at
      t.string :status, null: false, default: "connected"
      t.timestamps
    end
    add_index :accounts, %i[user_id plaid_account_id], unique: true

    create_table :transactions do |t|
      t.references :user, null: false, foreign_key: true
      t.references :account, null: false, foreign_key: true
      t.string :plaid_transaction_id
      t.string :investment_transaction_id
      t.string :pending_transaction_id
      t.date :transaction_date, null: false
      t.date :authorized_date
      t.string :name, null: false
      t.string :merchant_name
      t.string :original_description
      t.decimal :amount, precision: 18, scale: 2, null: false
      t.string :iso_currency_code
      t.string :unofficial_currency_code
      t.string :category
      t.boolean :pending, null: false, default: false
      t.boolean :removed, null: false, default: false
      t.string :transaction_kind, null: false, default: "banking"
      t.json :metadata, null: false, default: {}
      t.timestamps
    end
    add_index :transactions, %i[user_id plaid_transaction_id], unique: true, where: "plaid_transaction_id IS NOT NULL"
    add_index :transactions, %i[user_id investment_transaction_id], unique: true, where: "investment_transaction_id IS NOT NULL"
    add_index :transactions, %i[user_id transaction_date]

    create_table :securities do |t|
      t.references :user, null: false, foreign_key: true
      t.string :plaid_security_id, null: false
      t.string :name
      t.string :ticker_symbol
      t.string :security_type
      t.string :iso_currency_code
      t.decimal :close_price, precision: 18, scale: 6
      t.date :close_price_as_of
      t.timestamps
    end
    add_index :securities, %i[user_id plaid_security_id], unique: true

    create_table :holdings do |t|
      t.references :user, null: false, foreign_key: true
      t.references :account, null: false, foreign_key: true
      t.references :security, null: false, foreign_key: true
      t.decimal :quantity, precision: 24, scale: 8
      t.decimal :institution_price, precision: 18, scale: 6
      t.decimal :institution_value, precision: 18, scale: 2
      t.decimal :cost_basis, precision: 18, scale: 2
      t.string :iso_currency_code
      t.timestamps
    end
    add_index :holdings, %i[account_id security_id], unique: true

    create_table :balance_snapshots do |t|
      t.references :user, null: false, foreign_key: true
      t.references :account, null: false, foreign_key: true
      t.date :snapshot_date, null: false
      t.decimal :balance, precision: 18, scale: 2, null: false
      t.string :iso_currency_code
      t.timestamps
    end
    add_index :balance_snapshots, %i[account_id snapshot_date], unique: true

    create_table :growth_assumptions do |t|
      t.references :user, null: false, foreign_key: true
      t.references :account, null: false, foreign_key: true, index: { unique: true }
      t.decimal :annual_return_percent, precision: 7, scale: 3, null: false, default: 5
      t.decimal :monthly_contribution, precision: 18, scale: 2, null: false, default: 0
      t.timestamps
    end
    create_table :model_settings do |t|
      t.references :user, null: false, foreign_key: true, index: { unique: true }
      t.string :provider_type, null: false, default: "ollama"
      t.string :base_url, null: false, default: "http://127.0.0.1:11434"
      t.string :model_identifier, null: false, default: "llama3.2"
      t.text :api_key
      t.integer :timeout_seconds, null: false, default: 60
      t.timestamps
    end
    create_table :insight_runs do |t|
      t.references :user, null: false, foreign_key: true
      t.string :status, null: false, default: "draft"
      t.date :date_from, null: false
      t.date :date_to, null: false
      t.json :account_ids, null: false, default: []
      t.integer :transaction_count, null: false, default: 0
      t.text :context_preview
      t.text :result_markdown
      t.string :error_message
      t.datetime :sent_at
      t.datetime :completed_at
      t.timestamps
    end
  end
end
