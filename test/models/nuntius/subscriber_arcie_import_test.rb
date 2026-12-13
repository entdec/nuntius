# frozen_string_literal: true

require "test_helper"

module Nuntius
  # With config.subscribers_import = :arcie, a list's subscribers are imported with arcie-rails
  class SubscriberArcieImportTest < ActiveSupport::TestCase
    setup do
      @original_definitions = Nuntius::Subscriber.arcie_definitions
      @registry = Arcie::Rails.send(:registry)
      @registered = @registry.key?(Nuntius::Subscriber::ARCIE_RESOURCE)
      @registered_value = @registry[Nuntius::Subscriber::ARCIE_RESOURCE]
      Nuntius::Subscriber.declare_arcie_importer
      @list = Nuntius::List.create!(name: "Members", slug: "members", account: accounts(:one))
      @other_list = Nuntius::List.create!(name: "Others", slug: "others", account: accounts(:one))
    end

    teardown do
      Nuntius::Subscriber.arcie_definitions = @original_definitions
      if @registered
        @registry[Nuntius::Subscriber::ARCIE_RESOURCE] = @registered_value
      else
        @registry.delete(Nuntius::Subscriber::ARCIE_RESOURCE)
      end
    end

    def import(csv, list = @list)
      importer = Nuntius::Subscriber.arcie_importer(:list, target: list)
      importer.import(StringIO.new(csv))
      importer
    end

    test "a discarded list can't be imported into, and an import with no target imports nothing to count" do
      definition = Nuntius::Subscriber.arcie_importable_definition(:list)

      assert_includes definition.target_scope.call, @list
      @list.discard
      assert_not_includes definition.target_scope.call, @list
      assert_nothing_raised { definition.call_after_import(inserted: [], updated: [], target: nil) }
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
      other = @other_list.subscribers.create!(email: "other@example.com")

      import("id,list_id,email\n#{other.id},#{@other_list.id},romeo@example.com\n")

      subscriber = @list.subscribers.find_by!(email: "romeo@example.com")
      assert_equal @list, subscriber.list
      assert_not_equal other.id, subscriber.id
      assert_not_includes subscriber.metadata.to_h.keys, "id"
      assert_not_includes subscriber.metadata.to_h.keys, "list_id"
      assert_equal @other_list, other.reload.list
      assert_equal "other@example.com", other.email
      assert_equal [other], @other_list.subscribers.to_a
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
      Arcie::Rails::Definition.stub(:method_defined?, ->(name, *) { name != :target_scope }) do
        error = assert_raises(RuntimeError) { Nuntius::Subscriber.declare_arcie_importer }

        assert_match(/arcie-rails 0.3/, error.message)
      end
    end
  end
end
