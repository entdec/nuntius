# frozen_string_literal: true

require "test_helper"

module Nuntius
  # A template an app sends by its key (Nuntius.deliver): the account's own,
  # else the global one; for a global only key only the global one
  class TemplateKeyTest < ActiveSupport::TestCase
    setup do
      @own = accounts(:one)
      @root = Account.create!(name: "Root")
    end

    teardown { Nuntius.config.global_only_keys = [] }

    def keyed(account, key = "welcome", **attributes)
      Template.create!({description: "Welcome", klass: "User", transport: "mail", event: "on_demand", to: "{{ user.email }}", html: "Hi", account:, key:}.merge(attributes))
    end

    test "the account's own wins over the global one, a disabled one doesn't count" do
      global = keyed(@root, global: true)
      own = keyed(@own)

      assert_equal own, Template.for_key(:welcome, @own)
      assert_equal global, Template.for_key("welcome", @root)
      own.update!(enabled: false)
      assert_equal global, Template.for_key(:welcome, @own)
      assert_nil Template.for_key(:other, @own)
    end

    test "for a global only key only the global one" do
      Nuntius.config.global_only_keys = %w[welcome]
      global = keyed(@root, global: true)
      keyed(@own)

      assert_equal global, Template.for_key(:welcome, @own)
    end

    test "a key is unique per account" do
      keyed(@own)

      assert_raises(ActiveRecord::RecordInvalid) { keyed(@own) }
      assert keyed(@root)
    end

    test "a template with a key isn't deleted" do
      template = keyed(@own)

      assert_not template.destroy
      assert Template.exists?(template.id)
      assert Template.create!(description: "Plain", klass: "User", transport: "mail", event: "on_demand", html: "Hi").destroy
    end
  end
end
