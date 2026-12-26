class AddSpendingPreferences < ActiveRecord::Migration[8.1]
  def change
    create_table :account_groups do |t|
      t.references :user, null: false, foreign_key: true
      t.string :name, null: false
      t.json :member_ids, null: false, default: []
      t.boolean :favorite, null: false, default: false
      t.timestamps
      t.index [ :user_id, :name ], unique: true
      t.index :user_id, unique: true, where: "favorite = 1", name: "one_default_group"
    end
  end
end
