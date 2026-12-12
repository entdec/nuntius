class LowercaseNuntiusSubscriberEmails < ActiveRecord::Migration[8.1]
  # Emails are stored in lowercase (as the model now does), so an import's email matches the stored one by its column
  def up
    execute "UPDATE nuntius_subscribers SET email = LOWER(email) WHERE email <> LOWER(email)"
  end

  def down
  end
end
