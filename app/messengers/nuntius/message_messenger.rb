# frozen_string_literal: true

module Nuntius
  class MessageMessenger < ApplicationMessenger
    template_scope ->(message) { all }
  end
end
