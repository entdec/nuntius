# This migration comes from arcie (originally 20261212000000)
class CreateArcieExports < ActiveRecord::Migration[7.1]
  def change
    create_table :arcie_exports, id: primary_key_type do |t|
      t.string :resource, null: false
      # The CSV itself is the export's file (Active Storage), once it's written
      t.string :status, null: false, default: "exporting"
      # The records to export, the ones written so far and the rows of the file
      t.integer :records_count
      t.integer :processed_count
      t.integer :rows_count
      t.text :error_message
      # The job writing the file, and when it last made progress
      t.string :job_id
      t.datetime :heartbeat_at
      # The user who started the export, matching the type of users.id (uuid or bigint)
      t.references :user, type: user_key_type
      # What the export belongs to, as an account, see Arcie::Rails.current_owner
      t.string :owner_type
      t.string :owner_id
      t.timestamps

      t.index :created_at
      t.index [:resource, :created_at]
      t.index [:owner_type, :owner_id, :created_at]
    end
  end

  private

  # The app's primary key type, as its generators have it (config.generators' primary_key_type: :uuid), else bigint
  def primary_key_type
    ::Rails.configuration.generators.options.dig(:active_record, :primary_key_type) || :primary_key
  end

  def user_key_type
    return :bigint unless table_exists?(:users)

    (columns(:users).find { |column| column.name == "id" }&.type == :uuid) ? :uuid : :bigint
  end
end
