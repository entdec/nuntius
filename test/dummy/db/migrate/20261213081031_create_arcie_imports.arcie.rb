# This migration comes from arcie (originally 20261027000000)
class CreateArcieImports < ActiveRecord::Migration[7.1]
  def change
    create_table :arcie_imports, id: primary_key_type do |t|
      t.string :resource, null: false
      # The CSV itself is the import's file (Active Storage), its results after a run too
      t.string :filename
      t.string :status, null: false, default: "draft"
      t.integer :rows_count
      t.integer :processed_count
      t.integer :imported_count
      t.integer :failed_count
      t.text :error_message
      # The job running a test import or import, and when it last made progress
      t.string :job_id
      t.datetime :heartbeat_at
      t.datetime :tested_at
      t.datetime :imported_at
      # The user who created the import, matching the type of users.id (uuid or bigint)
      t.references :user, type: user_key_type
      # What the import belongs to, as an account, see Arcie::Rails.current_owner. Its id
      # is a string, so an owner of any key type fits.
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
