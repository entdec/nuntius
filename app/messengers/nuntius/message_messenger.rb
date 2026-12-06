# frozen_string_literal: true

module Nuntius
  # Its own class, not the app's ApplicationMessenger: an app needn't have one
  class MessageMessenger < BaseMessenger
    template_scope ->(message) { all }
  end
end
