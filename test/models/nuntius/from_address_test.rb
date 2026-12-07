# frozen_string_literal: true

require "test_helper"

module Nuntius
  # When the app decides whom an account's emails are from: the part before the @ at its domain, or one fixed
  # address; and the From an email is sent with (config.mail_from)
  class FromAddressTest < ActiveSupport::TestCase
    setup do
      @account = accounts(:one)
      # The config runs its procs on itself: the domains by a local, not an instance variable
      domains = @domains = {@account.id => "club.example"}
      Nuntius.config.from_domain = ->(account) { domains[account.id] }
      Nuntius.config.fixed_from = ->(account) { "hello+#{account.id}@platform.example" unless domains[account.id] }
    end

    teardown do
      Nuntius.config.from_domain = ->(account) {}
      Nuntius.config.fixed_from = ->(account) {}
      Nuntius.config.mail_from = ->(message) {}
    end

    def template(**attributes) = Template.new({account: @account, klass: "User", transport: "mail", event: "on_demand", description: "Hi"}.merge(attributes))

    test "with a domain only the part before the @ is chosen, also for a new one; the editor has no From" do
      record = template(from_local: "secretariaat")
      assert_equal ["secretariaat@club.example", "secretariaat"], [record.from, record.from_local]

      record.from_local = "bestuur@elders.example"
      assert_equal "bestuur@club.example", record.from
      record.from_local = " "
      assert_nil record.from

      assert record.from_by_app?
      assert_equal "board", template(from: "Board <board@club.example>").from_local
      assert_not_includes record.send(:design_attributes).keys, "from"
      assert_includes Campaign.new(account: @account, transport: "mail").send(:design_attributes).keys.to_a, "linkTracking"
    end

    test "without a domain its one fixed address, nothing to choose" do
      @domains.clear
      record = template(from_local: "secretariaat")

      assert_nil record.from
      assert_equal "hello+#{@account.id}@platform.example", record.fixed_from
      assert record.from_by_app?
    end

    test "an app that doesn't decide it: the editor's From, as before" do
      Nuntius.config.from_domain = ->(account) {}
      Nuntius.config.fixed_from = ->(account) {}

      assert_not template.from_by_app?
      assert_includes template.send(:design_attributes).keys, "from"
    end

    test "an email is sent from what config.mail_from gives, else as it was made" do
      message = Message.create!(transport: "mail", to: "lid@example.com", from: "old@elders.example", html: "<p>Hi</p>")
      Nuntius.config.mail_from = ->(message) { "Club <#{message.from.split("@").first}@club.example>" }

      MailTransport.new.deliver(message)
      assert_equal "Club <old@club.example>", message.reload.from

      Nuntius.config.mail_from = ->(message) {}
      other = Message.create!(transport: "mail", to: "lid@example.com", from: "as@made.example", html: "<p>Hi</p>")
      MailTransport.new.deliver(other)
      assert_equal "as@made.example", other.reload.from
    end
  end
end
