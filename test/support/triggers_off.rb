# frozen_string_literal: true

# For a test of an app that sends templates itself: with config.triggers off
# for its tests, on again after them
module TriggersOff
  extend ActiveSupport::Concern

  included do
    setup { Nuntius.config.triggers = false }
    teardown { Nuntius.config.triggers = true }
  end

  # Runs the block with config.triggers off
  def self.off
    Nuntius.config.triggers = false
    yield
  ensure
    Nuntius.config.triggers = true
  end
end
