# frozen_string_literal: true

require "test_helper"
require Nuntius::Engine.root.join("db/migrate/20261207080000_unique_nuntius_subscriber_emails")
require Nuntius::Engine.root.join("db/migrate/20261213100000_lowercase_nuntius_subscriber_emails")

module Nuntius
  # An email address is on a list once, whatever its case
  class SubscriberEmailTest < ActiveSupport::TestCase
    test "the same address on a list again is refused, on another list it isn't" do
      list = nuntius_lists(:valentines)

      again = list.subscribers.new(email: " Romeo@Example.com ")
      assert_not again.valid?
      assert again.errors.added?(:email, :taken)
      assert nuntius_lists(:helpers).subscribers.create!(email: "romeo@example.com")
      assert_raises(ActiveRecord::RecordNotUnique) { Subscriber.insert_all!([{list_id: list.id, email: "ROMEO@example.com"}]) }
    end

    test "an email is stored in lowercase, and found whatever its case" do
      subscriber = nuntius_lists(:helpers).subscribers.create!(email: "  Romeo@Example.COM ")

      assert_equal "romeo@example.com", subscriber.reload[:email]
      assert_equal [subscriber.id], nuntius_lists(:helpers).subscribers.with_email("ROMEO@example.com").pluck(:id)
    end

    test "the migration lowercases stored emails" do
      romeo = nuntius_subscribers(:romeo)
      romeo.update_column(:email, "Juliet@Example.com")

      ActiveRecord::Migration.suppress_messages { LowercaseNuntiusSubscriberEmails.new.up }

      assert_equal "juliet@example.com", romeo.reload[:email]
    end

    test "the migration trims stored emails too, leaves clean ones, and makes a blank one none" do
      romeo = nuntius_subscribers(:romeo)
      list = romeo.list
      clean = list.subscribers.create!(email: "clean@example.com")
      blank = Subscriber.insert_all!([{list_id: list.id, email: "   ", created_at: Time.current, updated_at: Time.current}]).first["id"]
      romeo.update_column(:email, "  Juliet@Example.com ")
      clean_updated_at = clean.reload.updated_at

      ActiveRecord::Migration.suppress_messages { LowercaseNuntiusSubscriberEmails.new.up }

      assert_equal "juliet@example.com", romeo.reload[:email]
      assert_equal "clean@example.com", clean.reload[:email]
      assert_nil Subscriber.find(blank)[:email]
      assert_equal clean_updated_at, clean.updated_at
    end

    test "an address that isn't one is refused when it's given or changed; one stored before can still be unsubscribed" do
      list = nuntius_lists(:valentines)
      assert list.subscribers.new(email: "juliet@example.com").valid?
      %w[example.com juliet_at_example.com juliet@ juliet@example,com].each do |email|
        subscriber = list.subscribers.new(email:)
        assert_not subscriber.valid?, email
        assert subscriber.errors.added?(:email, :invalid), email
      end

      romeo = nuntius_subscribers(:romeo)
      romeo.update_column(:email, "montague.example.com")
      assert romeo.update(unsubscribed_at: Time.current)
    end

    test "importing an address that's on the list updates it rather than adding it again" do
      list = nuntius_lists(:valentines)
      blob = ActiveStorage::Blob.create_and_upload!(io: StringIO.new("first_name,email\nRomeo J.,ROMEO@example.com\nJuliet,juliet@example.com"), filename: "list.csv")

      assert_difference -> { list.subscribers.count }, 1 do
        ImportSubscribersJob.perform_now(list, blob, nil)
      end
      assert_equal "Romeo J.", nuntius_subscribers(:romeo).reload.first_name
    end

    test "the migration makes one of an address on a list more than once: the first, unsubscribed if one was, with their messages" do
      list = nuntius_lists(:valentines)
      romeo = nuntius_subscribers(:romeo)
      connection = Subscriber.connection
      connection.remove_index :nuntius_subscribers, name: "index_nuntius_subscribers_on_list_id_and_email"
      later = Subscriber.insert_all!([{list_id: list.id, email: "ROMEO@example.com ", unsubscribed_at: 1.day.ago, test_recipient: true, created_at: 1.minute.from_now, updated_at: Time.current}]).first["id"]
      message = Message.create!(transport: "mail", to: "romeo@example.com", subscriber_id: later)

      UniqueNuntiusSubscriberEmails.new.up

      assert_equal [romeo.id], list.subscribers.with_email("romeo@example.com").pluck(:id)
      assert romeo.reload.unsubscribed_at
      assert romeo.test_recipient
      assert_equal romeo.id, message.reload.subscriber_id
      assert_equal list.subscribers.count, list.reload.subscribers_count
    end
  end
end
