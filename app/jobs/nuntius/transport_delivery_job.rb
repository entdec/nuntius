# frozen_string_literal: true

# This job will be called only once for each provider sent out to deliver the job
module Nuntius
  class TransportDeliveryJob < ApplicationJob
    # A message's inline images and attachments are uploaded once their transaction commits, which this job can
    # run before: their files aren't there yet. Tried again a little later, rather than left pending.
    retry_on ActiveStorage::FileNotFoundError, wait: 5.seconds, attempts: 5
    def perform(provider_name, message)
      return if message.delivered_or_blocked?
      return if message.parent_message&.delivered_or_blocked?

      if message.provider != provider_name
        original_message = message
        message = message.dup
        message.parent_message = original_message
        message.pending
        message.provider_id = ""
      end
      message.provider = provider_name
      message.save!

      provider = Nuntius::BaseProvider.class_from_name(provider_name, message.transport).new(message)
      message = provider.deliver
      message.save! unless message.pending?

      # First refresh check is after 5 seconds
      if message.delivered_or_blocked?
        message.cleanup!
      elsif !Rails.env.development? && !Rails.env.test?
        Nuntius::TransportRefreshJob.set(wait: 5).perform_later(provider_name, message)
      end
    end
  end
end
