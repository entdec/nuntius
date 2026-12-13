# frozen_string_literal: true

require "test_helper"

module Nuntius
  # With config.subscribers_import = :arcie, a list's subscribers are imported with arcie-rails
  class SubscriberArcieImportTest < ActiveSupport::TestCase
    setup do
      Nuntius::Subscriber.declare_arcie_importer
      @list = Nuntius::List.create!(name: "Members", slug: "members", account: accounts(:one))
      @other_list = Nuntius::List.create!(name: "Others", slug: "others", account: accounts(:one))
    end

    def import(csv, list = @list)
      importer = Nuntius::Subscriber.arcie_importer(:list, target: list)
      importer.import(StringIO.new(csv))
      importer
    end

    test "rows go into the target list" do
      other = @other_list.subscribers.create!(email: "other@example.com")

      import("email,first_name\njuliet@example.com,Juliet\nromeo@example.com,Romeo\n")

      assert_equal %w[juliet@example.com romeo@example.com], @list.subscribers.order(:email).pluck(:email)
      assert_equal [other], @other_list.subscribers.to_a
    end

    test "a row matches the list's subscriber by email whatever its case" do
      @list.subscribers.create!(email: "romeo@example.com", first_name: "Romeo")

      importer = import("email,first_name,last_name\nROMEO@Example.com,Romeo,Montague\n")

      assert_equal 0, importer.failed_count
      assert_equal 1, @list.subscribers.count
      assert_equal "Montague", @list.subscribers.first.last_name
    end

    test "list_id and id columns are ignored" do
      made_up = SecureRandom.uuid

      import("id,list_id,email\n#{made_up},#{@other_list.id},romeo@example.com\n")

      subscriber = @list.subscribers.find_by!(email: "romeo@example.com")
      assert_equal @list, subscriber.list
      assert_not_equal made_up, subscriber.id
      assert_equal 0, @other_list.subscribers.count
    end

    test "extra columns go into metadata" do
      import("email,organisation\nromeo@example.com,Montague\n")

      assert_equal "Montague", @list.subscribers.find_by!(email: "romeo@example.com").metadata["organisation"]
    end

    test "metadata of an existing subscriber" do
      subscriber = @list.subscribers.create!(email: "romeo@example.com", metadata: {"city" => "Verona"})

      import("email,organisation\nromeo@example.com,Montague\n")

      # Pinned: arcie's extra_attributes_store replaces the whole metadata with the CSV's extra columns,
      # so a key the CSV leaves out (city) is dropped, not kept. A change in arcie shows here.
      assert_equal({"organisation" => "Montague"}, subscriber.reload.metadata)
    end

    test "an email that isn't an address fails its row" do
      importer = import("email\nnot-an-address\n")

      assert_equal 1, importer.failed_count
      assert_includes importer.result.dig(1, :errors).keys, :email
      assert_equal 0, @list.subscribers.count
    end

    test "after_import recounts the list's subscribers" do
      @list.subscribers.create!(email: "romeo@example.com")
      @list.update_column(:subscribers_count, 0)

      Nuntius::Subscriber.arcie_importable_definition(:list).call_after_import(inserted: [], updated: [], target: @list)

      assert_equal @list.subscribers.count, @list.reload.subscribers_count
    end

    test "the target scope is the current account's lists" do
      other = Nuntius::List.create!(name: "Theirs", slug: "theirs", account: Account.create!(name: "other"))

      lists = Nuntius::Subscriber.arcie_importable_definition(:list).target_scope.call

      assert_includes lists, @list
      assert_not_includes lists, other
    end

    test "without arcie-rails' targets it says what's missing" do
      original = Arcie::Rails::Definition.method(:method_defined?)
      Arcie::Rails::Definition.define_singleton_method(:method_defined?) { |name, *rest| (name == :target_scope) ? false : original.call(name, *rest) }

      error = assert_raises(RuntimeError) { Nuntius::Subscriber.declare_arcie_importer }

      assert_match(/arcie-rails 0.3/, error.message)
    ensure
      Arcie::Rails::Definition.singleton_class.remove_method(:method_defined?)
    end
  end
end
