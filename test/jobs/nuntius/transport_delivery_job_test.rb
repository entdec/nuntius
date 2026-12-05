# frozen_string_literal: true

require "test_helper"
require "minitest/mock"

module Nuntius
  # A message's inline image is uploaded after its transaction commits, which the delivery job can run before: the
  # job tries again a little later rather than leaving the message pending
  class TransportDeliveryJobTest < ActiveJob::TestCase
    test "a file not uploaded yet is tried again a few seconds later" do
      message = Message.create!(transport: "mail", provider: "smtp", to: "jan@example.com", subject: "Hi", html: "Hi")
      # A provider whose message's inline image isn't in storage yet
      missing_file = Class.new do
        def initialize(_message) = nil

        def deliver = raise(ActiveStorage::FileNotFoundError)
      end

      BaseProvider.stub(:class_from_name, missing_file) do
        assert_enqueued_with(job: TransportDeliveryJob, args: ["smtp", message]) do
          TransportDeliveryJob.perform_now("smtp", message)
        end
      end

      assert message.reload.pending?
    end
  end
end
