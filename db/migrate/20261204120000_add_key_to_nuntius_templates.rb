class AddKeyToNuntiusTemplates < ActiveRecord::Migration[8.1]
  def change
    # What the app sends a template by (Nuntius.deliver), set by the app, unique per account
    add_column :nuntius_templates, :key, :string
    add_index :nuntius_templates, [:account_id, :key], unique: true, where: "key IS NOT NULL"
  end
end
