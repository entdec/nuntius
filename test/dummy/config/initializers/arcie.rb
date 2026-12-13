# frozen_string_literal: true

# Arcie's controllers inherit from the dummy app's, which sets Current.account (the first account's, there
# are no users): the importer's target scope is the current account's lists
Arcie::Rails.parent_controller = "ApplicationController"
