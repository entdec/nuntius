# frozen_string_literal: true

# Initializes the appropriate Messenger class and calls the event method
module Nuntius
  class MessengerJob < ApplicationJob
    def perform(obj, event, params = {})
      return unless obj
      # A job queued before config.triggers was switched off sends nothing either
      return unless Nuntius.config.triggers

      ActiveRecord::Base.transaction do
        messenger = Nuntius::BaseMessenger.messenger_for_obj(obj).new(obj, event, params)
        return unless messenger.handles_event?

        result = messenger.call
        return if result == false

        templates = messenger.templates
        messenger.dispatch(templates) if templates.exists?
      end
    end
  end
end
