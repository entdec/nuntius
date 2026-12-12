# frozen_string_literal: true

require "test_helper"

module Nuntius
  # Lists, campaigns and templates put away rather than deleted (discarded, with the discard gem), and campaigns and templates
  # duplicated
  class DiscardingTest < ActiveSupport::TestCase
    test "a discarded template isn't sent by its key, and one sent by key isn't discarded" do
      template = Template.create!(description: "Welcome", klass: "User", transport: "mail", event: "on_demand", to: "{{ user.email }}", html: "Hi", account: accounts(:one))
      assert template.discard
      assert template.reload.discarded?
      template.undiscard

      template.update!(key: "welcome")
      assert_equal template, Template.for_key(:welcome, accounts(:one))
      assert_not template.discardable?
      assert_not template.discard
      assert_not template.reload.discarded?

      template.update_columns(discarded_at: Time.current)
      assert_nil Template.for_key(:welcome, accounts(:one))
    end

    test "a discarded template isn't sent on its event" do
      template = nuntius_templates(:two_recipients_with_translations)
      assert_includes Template.where(id: template.id).kept, template

      template.discard
      assert_empty Template.where(id: template.id).kept
    end

    test "a campaign isn't discarded while it's scheduled or sending, and a discarded one isn't scheduled" do
      campaign = nuntius_campaigns(:valentines_day)

      %w[scheduled sending].each do |state|
        campaign.update_column(:state, state)
        assert_not campaign.discard, state
      end

      campaign.update_column(:state, "draft")
      assert campaign.can_schedule?
      assert campaign.discard
      assert_not campaign.can_schedule?

      campaign.undiscard
      campaign.list.discard
      assert_not campaign.reload.can_schedule?
    end

    test "a discarded list isn't offered to subscribe to" do
      list = nuntius_lists(:valentines)
      account = accounts(:one)
      assert_includes List.not_subscribed_by(account), list if account.respond_to?(:nuntius_subscriptions)

      list.discard
      assert_includes List.discarded, list
      assert_not_includes List.kept, list
    end

    test "a duplicated campaign is a new draft like it, to the same list" do
      campaign = nuntius_campaigns(:valentines_day)
      campaign.update_columns(state: "sent", publish_at: 1.day.ago)

      copy = campaign.duplicate

      assert copy.persisted?
      assert copy.draft?
      assert_nil copy.publish_at
      assert_equal "#{campaign.name} (copy)", copy.name
      assert_equal campaign.list, copy.list
      assert_equal campaign.subject, copy.subject
      assert_equal campaign.html, copy.html
      assert_empty copy.messages
    end

    test "a duplicated campaign of a discarded list has none" do
      campaign = nuntius_campaigns(:valentines_day)
      campaign.list.discard

      assert_nil campaign.duplicate.list
    end

    test "a duplicated template isn't enabled and has no key, and keeps its translations" do
      template = nuntius_templates(:two_recipients_with_translations)
      template.update!(description: "Greeting", key: "greeting")
      locale = nuntius_locales(:nl)
      data = locale.data.deep_dup
      data["nl"]["account"]["translationtest"]["mail"]["greeting"] = {"welcome" => "Welkom"}
      locale.update_column(:data, data)

      copy = template.duplicate

      assert copy.persisted?
      assert_equal "Greeting (copy)", copy.description
      assert_not copy.enabled
      assert_nil copy.key
      assert_equal template.html, copy.html
      assert_equal "Welkom", locale.reload.data.dig("nl", *copy.translation_scope.split("."), "welcome")
      assert_equal "Welkom", locale.data.dig("nl", *template.translation_scope.split("."), "welcome")
    end
  end
end
