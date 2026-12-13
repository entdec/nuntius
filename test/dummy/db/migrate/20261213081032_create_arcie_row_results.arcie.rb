# This migration comes from arcie (originally 20261027000001)
class CreateArcieRowResults < ActiveRecord::Migration[7.1]
  def change
    # No foreign key: results are written through a separate connection while the
    # import runs, see Arcie::ResultsRecord
    create_table :arcie_row_results, id: primary_key_type do |t|
      t.references :import, null: false, index: false, type: import_key_type
      t.integer :row_number, null: false
      t.string :record_id
      # Whether the row's record was inserted, or an existing one updated
      t.boolean :inserted
      t.json :messages

      t.index [:import_id, :row_number], unique: true
    end
  end

  private

  # The app's primary key type, as its generators have it (config.generators' primary_key_type: :uuid), else bigint
  def primary_key_type
    ::Rails.configuration.generators.options.dig(:active_record, :primary_key_type) || :primary_key
  end

  def import_key_type
    (columns(:arcie_imports).find { |column| column.name == "id" }&.type == :uuid) ? :uuid : :bigint
  end
end
