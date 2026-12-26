class StoreSpendingPreferences < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :spending_preferences, :text
    add_column :accounts, :budgeted, :boolean
  end
end
