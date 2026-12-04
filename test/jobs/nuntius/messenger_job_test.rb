# frozen_string_literal: true

require "test_helper"

module Nuntius
  # With config.triggers off, a job queued before the switch sends nothing
  class MessengerJobTriggersOffTest < ActiveJob::TestCase
    include TriggersOff

    test "a job queued before the switch sends nothing" do
      user = User.create!(name: "test", email: "test@example.com")
      template = Template.create!(description: "Active", klass: "User", transport: "mail", to: "test@example.org", html: "Hi")
      template.update_columns(event: "active")

      assert_no_difference -> { Message.count } do
        MessengerJob.perform_now(user, "active")
      end
    end
  end
end
