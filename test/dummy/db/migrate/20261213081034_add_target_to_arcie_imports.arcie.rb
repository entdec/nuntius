# This migration comes from arcie (originally 20261213000000)
class AddTargetToArcieImports < ActiveRecord::Migration[7.1]
  def change
    # The record an import goes into, as a list for its subscribers; strings, as the owner's
    add_column :arcie_imports, :target_type, :string
    add_column :arcie_imports, :target_id, :string
    add_index :arcie_imports, [:target_type, :target_id, :resource, :created_at]
  end
end
