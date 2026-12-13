class LowercaseNuntiusSubscriberEmails < ActiveRecord::Migration[8.1]
  # Emails are stored trimmed and in lowercase (as the model now does), so an import's email matches the stored one by
  # its column; one of only whitespace is none. The earlier migration made an address once per list by LOWER(TRIM(email)),
  # so this can't make two of them one.
  def up
    execute <<~SQL
      UPDATE nuntius_subscribers SET email = NULLIF(LOWER(TRIM(email)), '')
      WHERE email IS DISTINCT FROM NULLIF(LOWER(TRIM(email)), '')
    SQL
  end

  # Irreversible data cleanup: the emails as they were aren't kept, so there is nothing to undo
  def down
  end
end
