class AllowMultipleHoldingsPerAccount < ActiveRecord::Migration[8.1]
  def change
    remove_index :holdings, :account_id if index_exists?(:holdings, :account_id)
    add_index :holdings, :account_id
  end
end
