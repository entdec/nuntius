# frozen_string_literal: true

require "test_helper"

# With config.triggers off the admin offers no event, time, conditions or To:
# a template is content, sent when the app asks for it
class AdminTriggersOffTest < ActionDispatch::IntegrationTest
  include EmailDesignHelper
  include TriggersOff

  WHEN_FIELDS = %w[based_on event timestamp direction interval_amount interval_unit recurrence timebased_limit auto_description to].freeze

  setup do
    @layout = create_layout
  end

  def template(**attributes)
    Nuntius::Template.create!({description: "Welcome", klass: "User", transport: "mail", layout_id: @layout.id}.merge(attributes))
  end

  def assert_no_when(name)
    WHEN_FIELDS.each { |field| assert_select "[name='#{name}[#{field}]']", {count: 0}, "#{field} is offered" }
    assert_select "[name^='#{name}[conditions]']", count: 0
  end

  test "a designed template's editor has its class and Enabled, nothing of when or to whom" do
    get "/nuntius/admin/templates/#{template.id}/edit"

    assert_response :success
    assert_select "select[name='template[klass]']"
    assert_select "input[name='template[enabled]']"
    assert_no_when("template")
    # its description typed, not made from a sentence
    assert_select "[data-controller~='nuntius--description']", count: 0
    assert_select "input[name='template[description]']"
    options = JSON.parse(css_select("[data-controller='tess-edit']").first["data-tess-edit-options-value"])
    assert_equal({"template" => true, "triggers" => false, "recipients" => false}, options)
  end

  test "a template on the Edit tab has nothing of when or to whom either" do
    get "/nuntius/admin/templates/#{template(layout_id: nil).id}/edit"

    assert_response :success
    assert_select "select[name='template[klass]']"
    assert_no_when("template")
  end

  test "an event, conditions or To sent anyway aren't saved" do
    template = template(to: "kept@example.com")
    template.update_columns(conditions: {"match" => "all", "rules" => [{"variable" => "user.state", "operator" => "is", "value" => "active"}]})

    patch "/nuntius/admin/templates/#{template.id}", params: {template: {event: "active", based_on: "event", interval: "1 day", to: "x@example.com",
                                                                         conditions: {match: "all", rules: {"0" => {variable: "user.email", operator: "is", value: "x"}}}}}

    template.reload
    assert_equal "on_demand", template.event
    assert_nil template.interval
    assert_equal "kept@example.com", template.to
    assert_equal ["active"], template.conditions["rules"].map { |rule| rule["value"] }
  end

  test "a To in the editor's document isn't saved" do
    template = template(to: "kept@example.com")
    document = Nuntius::EmailDesign.document_with(layout_json, [], subject: "Hi", data: {"to" => "x@example.com"})

    patch "/nuntius/admin/templates/#{template.id}", params: {template: {design_json: document.to_json, design_mjml: @layout.mjml}}

    assert_equal "kept@example.com", template.reload.to
  end

  test "the templates table has a key column where the event's would be" do
    names = Nuntius::TemplatesTable.new.columns.reject(&:internal?).map(&:name)

    assert_includes names, :key
    assert_not_includes names, :event
    assert_equal names.index(:messages_count) - 1, names.index(:key), "where the event was"
    assert Nuntius::TemplatesTable.new.columns.none? { |column| column.name == :event }
  end

  test "a campaign has its list and publish time, no conditions" do
    campaign = Nuntius::Campaign.create!(name: "Spring", transport: "mail", list: nuntius_lists(:valentines), layout: @layout)

    get "/nuntius/admin/campaigns/#{campaign.id}/edit"

    assert_response :success
    assert_select "[name='campaign[list_id]']"
    assert_select "[name='campaign[publish_at]']"
    assert_select "[name^='campaign[conditions]']", count: 0

    campaign.update_columns(conditions: {"match" => "all", "rules" => [{"variable" => "subscriber.first_name", "operator" => "is", "value" => "kept"}]})
    patch "/nuntius/admin/campaigns/#{campaign.id}", params: {campaign: {conditions: {match: "all", rules: {"0" => {variable: "subscriber.first_name", operator: "is", value: "x"}}}}}
    assert_equal ["kept"], campaign.reload.conditions["rules"].map { |rule| rule["value"] }
  end
end
