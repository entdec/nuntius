# frozen_string_literal: true

require "test_helper"

# Nuntius.deliver: an app sends a template by its key, always
class Nuntius::DeliverTest < ActiveSupport::TestCase
  setup do
    @user = User.create!(name: "Jan", email: "jan@example.com")
    @template = Nuntius::Template.create!(description: "Code", klass: "User", transport: "mail", event: "on_demand", key: "sign_in_code",
      to: "{{ user.email }}", subject: "Code", html: "Your code {{ token }}",
      conditions: {"match" => "all", "rules" => [{"variable" => "user.name", "operator" => "is", "value" => "Piet"}]})
  end

  test "sends its template whatever its conditions, with the params as Liquid" do
    messages = Nuntius.deliver(:sign_in_code, @user, token: "123456")

    assert_equal ["jan@example.com"], messages.map(&:to)
    assert_includes messages.first.html, "Your code 123456"
  end

  test "to whom it says" do
    assert_equal ["other@example.com"], Nuntius.deliver(:sign_in_code, @user, to: "other@example.com").map(&:to)
  end

  test "also with config.triggers off" do
    TriggersOff.off { assert_equal 1, Nuntius.deliver(:sign_in_code, @user).size }
  end

  test "without a template it sends nothing, and reports it" do
    reported = []
    Rails.error.stub(:report, ->(error, **) { reported << error }) do
      assert_equal [], Nuntius.deliver(:unknown, @user)
    end

    assert_instance_of Nuntius::MissingTemplate, reported.first
  end

  test "without a template it's logged as an error too" do
    logged = StringIO.new
    Nuntius.config.stub(:logger, -> { Logger.new(logged) }) { Nuntius.deliver(:unknown, @user) }

    assert_match(/ERROR.*no template for key unknown/, logged.string)
  end
end
