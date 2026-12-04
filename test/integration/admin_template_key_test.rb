# frozen_string_literal: true

require "test_helper"

# A template the app sends by its key: the admin shows the key, doesn't set
# it, and doesn't delete the template
class AdminTemplateKeyTest < ActionDispatch::IntegrationTest
  setup do
    @template = Nuntius::Template.create!(description: "Code", klass: "User", transport: "mail", event: "on_demand", key: "sign_in_code", html: "Hi")
  end

  test "its page shows the key, read only" do
    get "/nuntius/admin/templates/#{@template.id}/edit"

    assert_response :success
    assert_select ".nuntius-template-key", /sign_in_code/
    assert_select "[name='template[key]']", count: 0
  end

  test "a key sent anyway isn't saved" do
    patch "/nuntius/admin/templates/#{@template.id}", params: {template: {key: "other", description: "Code"}}

    assert_equal "sign_in_code", @template.reload.key
  end

  test "what the app sends it by stays: its class, event, global and enabled aren't changed" do
    @template = Nuntius::Template.create!(description: "Sms code", klass: "User", transport: "sms", event: "on_demand", key: "sms_code", text: "Hi", global: true)

    patch "/nuntius/admin/templates/#{@template.id}", params: {template: {klass: "Account", event: "created", based_on: "event", global: "0", enabled: "0"}}

    @template.reload
    assert_equal ["User", "on_demand", true, true], [@template.klass, @template.event, @template.global, @template.enabled]
  end

  test "it isn't deleted, and says why" do
    delete "/nuntius/admin/templates/#{@template.id}"

    assert Nuntius::Template.exists?(@template.id)
    assert_response :unprocessable_entity
    assert_match(/sent by the app/i, response.body)
  end

  test "the templates table offers no delete for it" do
    show = Nuntius::TemplatesTable.definition[:actions][:delete][:show]

    assert_not show.call(@template)
    assert show.call(Nuntius::Template.new)
  end
end
