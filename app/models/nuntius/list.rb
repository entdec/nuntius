# frozen_string_literal: true

module Nuntius
  class List < ApplicationRecord
    include Nuntius::Concerns::Owned
    include Discard::Model

    has_many :subscribers, dependent: :delete_all

    validates :name, presence: true
    validates :slug, presence: true, uniqueness: true

    accepts_nested_attributes_for :subscribers, reject_if: :all_blank

    scope :subscribed_by, ->(nuntiable) { where(id: nuntiable.nuntius_subscriptions.select(:list_id)) }
    # A discarded list isn't offered
    scope :not_subscribed_by, ->(nuntiable) { kept.where.not(id: nuntiable.nuntius_subscriptions.select(:list_id)) }
  end
end
