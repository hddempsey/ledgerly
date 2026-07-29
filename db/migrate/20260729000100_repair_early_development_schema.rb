class RepairEarlyDevelopmentSchema < ActiveRecord::Migration[8.1]
  def change
    # This migration repairs databases created during the initial greenfield
    # build. The guards also make it safe on a brand-new installation.
    remove_index :transactions, :account_id if index_exists?(:transactions, :account_id)
    add_index :transactions, :account_id

    remove_index :growth_assumptions, :account_id if index_exists?(:growth_assumptions, :account_id)
    add_index :growth_assumptions, :account_id, unique: true

    if column_exists?(:model_settings, :model_name) && !column_exists?(:model_settings, :model_identifier)
      rename_column :model_settings, :model_name, :model_identifier
    end
  end
end
