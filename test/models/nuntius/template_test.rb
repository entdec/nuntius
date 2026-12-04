# frozen_string_literal: true

require "test_helper"

module Nuntius
  class TemplateTest < ActiveSupport::TestCase
    include ActiveJob::TestHelper

    setup do
      Mail::TestMailer.deliveries.clear
    end

    test "translation scope" do
      t = Template.new(transport: "slack", klass: "Cow", event: "moo")
      assert_equal "cow.moo.slack", t.translation_scope
    end

    test "interval_duration is zero seconds when it is not given" do
      t = Template.new
      assert_equal 0.seconds, t.interval_duration
    end

    test "interval_duration is calculated based on input" do
      t = Template.new(interval: "3 seconds")
      assert_equal 3.seconds, t.interval_duration

      t = Template.new(interval: "5 minutes")
      assert_equal 5.minutes, t.interval_duration

      t = Template.new(interval: "7 days")
      assert_equal 7.days, t.interval_duration
    end

    test "interval_time_range gives an empty range when there is no interval" do
      t = Template.new
      assert_equal 0.seconds..0.seconds, t.interval_time_range
    end

    test "interval_time_range for after events" do
      t = Template.new(interval: "3 hours", event: "after_the_fact")
      assert_equal timerange(4.hours.ago..3.hours.ago), timerange(t.interval_time_range)
    end

    test "interval_time_range for before events" do
      t = Template.new(interval: "2 hours", event: "before_the_fact")
      assert_equal timerange(1.hours.after..2.hour.after), timerange(t.interval_time_range)
    end

    test "delivering a mail to multiple recipients with translations should work" do
      perform_enqueued_jobs(only: [Nuntius::TransportDeliveryJob, Nuntius::MessengerJob]) do
        Nuntius.fire(:translationtest, accounts(:one), locale: "nl")
      end
      assert_performed_jobs 3

      assert_equal 2, Mail::TestMailer.deliveries.length
      mail = Mail::TestMailer.deliveries.first
      assert_equal "Smurrefluts", mail.subject
      assert_includes mail.html_part.body.to_s, "<b>Hoi</b>"
      mail = Mail::TestMailer.deliveries.last
      assert_equal "Smurrefluts", mail.subject
      Mail::TestMailer.deliveries.clear
    end

    test "template with attachment from url" do
      VCR.use_cassette("example_logo_with_content_disposition", match_requests_on: [:body]) do
        t = Template.new(transport: "mail", html: %(Hello {%attach 'https://www.example.com/assets/images/logo.png'%}), to: "test@example.com")
        m = t.new_messages({}).first
        assert_equal "<p>Hello</p>\n", m.html
        assert_equal 1, m.attachments.size

        attachment = m.attachments.first

        assert_equal "example_logo.png", attachment.content.filename.to_s
        assert_equal "image/png", attachment.content.content_type
      end
    end

    test "template with attachment from has one attachment" do
      account = Account.create!(name: "Test")

      account.logo.attach(io: File.open(Rails.root.join("..", "..", "test", "fixtures", "files", "logo_blue@3x.png")), filename: "logo_blue@3x.png", content_type: "image/png")

      t = Template.new(transport: "mail", html: %(Hello {%attach account.logo%}), to: "test@example.com")
      m = t.new_messages({}, {"account" => account}).first
      assert_equal "<p>Hello</p>\n", m.html
      assert_equal 1, m.attachments.size

      attachment = m.attachments.first

      assert_equal "logo_blue@3x.png", attachment.content.filename.to_s
      assert_equal "image/png", attachment.content.content_type
    end

    test "template with attachment from has many attachment" do
      account = Account.create!(name: "Test")

      account.attachments.attach(io: File.open(Rails.root.join("..", "..", "test", "fixtures", "files", "logo_blue@3x.png")), filename: "logo_blue@3x.png", content_type: "image/png")

      t = Template.new(transport: "mail", html: %(Hello {%assign atts = account.attachments | where: 'filename', 'logo_blue@3x.png'%}{%attach atts.first%}), to: "test@example.com")
      m = t.new_messages({}, {"account" => account}).first
      assert_equal "<p>Hello</p>\n", m.html
      assert_equal 1, m.attachments.size

      attachment = m.attachments.first

      assert_equal "logo_blue@3x.png", attachment.content.filename.to_s
      assert_equal "image/png", attachment.content.content_type
    end

    private

    def timerange(range)
      [range.begin.iso8601, range.end.iso8601]
    end
  end
end

module Nuntius
  # With config.triggers off, a template is sent on demand only
  class TemplateTriggersOffTest < ActiveSupport::TestCase
    include TriggersOff

    test "a template saved is sent on demand, its timing cleared" do
      template = Template.create!(description: "Born", klass: "User", transport: "mail", event: "before_born_on", interval: "2 weeks", recurrence: "yearly", html: "Hi")

      assert_equal "on_demand", template.event
      assert_nil template.interval
      assert_nil template.recurrence
    end

    test "its conditions and to stay stored" do
      template = Template.create!(description: "W", klass: "User", transport: "mail", event: "active", to: "a@example.com", html: "Hi",
        conditions: {"match" => "all", "rules" => [{"variable" => "user.state", "operator" => "is", "value" => "active"}]})

      assert_equal "a@example.com", template.to
      assert_equal 1, template.conditions["rules"].size
    end

    test "deliver_to sends whatever its conditions" do
      user = User.create!(name: "test", email: "test@example.com")
      template = Template.create!(description: "W", klass: "User", transport: "mail", to: "a@example.com", html: "Hi",
        conditions: {"match" => "all", "rules" => [{"variable" => "user.state", "operator" => "is", "value" => "active"}]})

      assert_equal 1, template.deliver_to(user).size
    end
  end
end
