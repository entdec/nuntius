class AddDiscardedAtToNuntiusRecords < ActiveRecord::Migration[8.1]
  def change
    # Archived (discarded, the discard gem's): out of the admin's tables but their Archived view, and not sent
    %i[nuntius_lists nuntius_campaigns nuntius_templates].each do |table|
      add_column table, :discarded_at, :datetime
      add_index table, :discarded_at
    end
  end
end
