# frozen_string_literal: true

require "test_helper"

# Discarding, restoring and duplicating from the admin, and taking a subscriber off a list
class AdminDiscardingTest < ActionDispatch::IntegrationTest
  test "a discarded campaign is only in the Discarded view, and restored from its page" do
    campaign = nuntius_campaigns(:valentines_day)

    post "/nuntius/admin/campaigns/#{campaign.id}/discard"
    assert_redirected_to "/nuntius/admin/campaigns"
    assert campaign.reload.discarded?

    get "/mensa/tables/nuntius%2Fcampaigns", params: {turbo_frame_id: "campaigns"}
    assert_not_includes response.body, campaign.name
    get "/mensa/tables/nuntius%2Fcampaigns", params: {turbo_frame_id: "campaigns", table_view_id: "discarded"}
    assert_includes response.body, campaign.name

    get "/nuntius/admin/campaigns/#{campaign.id}/edit"
    assert_select ".nuntius-page__actions a[href='/nuntius/admin/campaigns/#{campaign.id}/undiscard']"

    post "/nuntius/admin/campaigns/#{campaign.id}/undiscard"
    assert_not campaign.reload.discarded?
  end

  test "a duplicated campaign opens as a new draft" do
    campaign = nuntius_campaigns(:valentines_day)

    assert_difference -> { Nuntius::Campaign.count } do
      post "/nuntius/admin/campaigns/#{campaign.id}/duplicate"
    end
    copy = Nuntius::Campaign.order(:created_at).last
    assert_redirected_to "/nuntius/admin/campaigns/#{copy.id}/edit"
    assert copy.draft?
  end

  test "a duplicated template opens, not enabled" do
    template = nuntius_templates(:two_recipients_with_translations)

    post "/nuntius/admin/templates/#{template.id}/duplicate"

    copy = Nuntius::Template.order(:created_at).last
    assert_redirected_to "/nuntius/admin/templates/#{copy.id}/edit"
    assert_not copy.enabled

    get "/nuntius/admin/templates/#{copy.id}/edit"
    assert_response :success
    assert_select ".nuntius-page__actions a[href='/nuntius/admin/templates/#{copy.id}/duplicate']"
  end

  test "a discarded template is out of the table, and a discarded list can't be chosen for a new campaign" do
    template = nuntius_templates(:two_recipients_with_translations)
    template.update_columns(description: "Discarded greeting")
    post "/nuntius/admin/templates/#{template.id}/discard"
    assert template.reload.discarded?
    get "/mensa/tables/nuntius%2Ftemplates", params: {turbo_frame_id: "templates"}
    assert_not_includes response.body, "Discarded greeting"

    list = Nuntius::List.create!(name: "Old list", slug: "old-list", account: accounts(:one))
    post "/nuntius/admin/lists/#{list.id}/discard"
    assert list.reload.discarded?
    get "/nuntius/admin/campaigns/new", params: {transport: "sms"}
    assert_select "option", text: "Old list", count: 0
    get "/mensa/tables/nuntius%2Flists", params: {turbo_frame_id: "lists"}
    assert_not_includes response.body, "Old list"

    get "/nuntius/admin/lists/#{list.id}/edit"
    assert_select ".nuntius-page__actions a[href='/nuntius/admin/lists/#{list.id}/undiscard']"
  end

  test "a subscriber is unsubscribed from their page and subscribed again" do
    subscriber = nuntius_subscribers(:romeo)
    list = subscriber.list

    get "/nuntius/admin/lists/#{list.id}/subscribers/#{subscriber.id}/edit"
    assert_select ".nuntius-page__actions a[href='/nuntius/admin/lists/#{list.id}/subscribers/#{subscriber.id}/unsubscribe']"

    post "/nuntius/admin/lists/#{list.id}/subscribers/#{subscriber.id}/unsubscribe"
    assert_redirected_to "/nuntius/admin/lists/#{list.id}/subscribers/#{subscriber.id}/edit"
    assert subscriber.reload.unsubscribed_at

    post "/nuntius/admin/lists/#{list.id}/subscribers/#{subscriber.id}/resubscribe"
    assert_nil subscriber.reload.unsubscribed_at
  end

  test "subscribers are found by their metadata and name" do
    list = nuntius_lists(:valentines)
    list.subscribers.create!(first_name: "Zeno", last_name: "Quist", email: "zeno@example.com", metadata: {"organisation" => "Acme Widgets"})

    get "/mensa/tables/nuntius%2Fsubscribers", params: {turbo_frame_id: "subscribers", params: {list_id: list.id}, query: "acme widg"}
    assert_includes response.body, "zeno@example.com"

    get "/mensa/tables/nuntius%2Fsubscribers", params: {turbo_frame_id: "subscribers", params: {list_id: list.id}, query: "zeno quist"}
    assert_includes response.body, "zeno@example.com"
  end
end
