# frozen_string_literal: true

module Nuntius
  class Campaign < ApplicationRecord
    include Nuntius::Concerns::Owned
    include Nuntius::Concerns::Yamlify
    include Nuntius::Concerns::EmailDesigned
    include Nuntius::Concerns::Conditional
    include Nuntius::Concerns::FromAddress
    include Discard::Model

    before_discard { throw :abort unless discardable? }

    yamlify :metadata

    # What a campaign sends: to its subscribers' email addresses or phone numbers
    TRANSPORTS = %w[mail sms voice].freeze

    # Besides From, what its editor's root has of it, by transport
    # (app/javascript/nuntius/blocks/email.js and kits/messages.js)
    DESIGN_ATTRIBUTES = {
      "mail" => {"linkTracking" => :link_tracking, "openTracking" => :open_tracking},
      "sms" => {"text" => :text},
      "voice" => {"text" => :text}
    }.freeze

    # Designed without one, but it isn't sent without one (see schedule)
    belongs_to :list, optional: true
    accepts_nested_attributes_for :list, reject_if: :all_blank

    belongs_to :old_layout, class_name: "Nuntius::OldLayout", optional: true
    belongs_to :layout, optional: true
    validates_same_account :list, :layout
    has_many :messages, -> { where(test_message: false) }, class_name: "Nuntius::Message"
    # Sent to the list's test recipients, before the campaign is (see #send_test)
    has_many :test_messages, -> { where(test_message: true) }, class_name: "Nuntius::Message"
    validates :name, presence: true
    validate :subscription_link, if: -> { email_design? && list&.allow_unsubscribe }

    state_machine initial: :draft do
      # A scheduled campaign is published by CampaignPublishJob at its
      # publish_at, or within a minute without one
      event :schedule do
        transition draft: :scheduled, if: :sendable?
      end

      event :deschedule do
        transition scheduled: :draft
      end

      event :publish do
        transition scheduled: :sending
      end

      event :sent do
        transition sending: :sent
      end

      # Stops a campaign without sending (the rest of) it, keeping the messages
      # it sent so far
      event :cancel do
        transition [:draft, :scheduled, :sending] => :cancelled
      end

      after_transition(on: :schedule) do |campaign, transition|
        CampaignPublishJob.set(wait: 1.minute).perform_later
      end

      after_transition(on: :publish) do |campaign, transition|
        DeliverCampaignService.perform_later(campaign: campaign)
      end
    end

    # What it is, as a new draft to change and send again, with its images
    def duplicate
      copy = Campaign.new(attributes.except(*%w[id name state publish_at discarded_at created_at updated_at]))
      copy.assign_attributes(name: I18n.t("nuntius.duplicate.name", name: name), list: (list unless list&.discarded?))
      copy.save!(validate: false)
      copy.images.attach(images.map(&:blob)) if images.attached?
      copy
    end

    # Not while it's on its way
    def discardable?
      kept? && !scheduled? && !sending?
    end

    # Sends the campaign as it is now to its list's test recipients, as often as
    # needed; returns their test messages
    def send_test
      DeliverCampaignService.perform(campaign: self, test_only: true).messages
    end

    # The scope of the keys starting with a dot that its Liquid translates
    # (see I18nStore): its layout's, which a template's starts with too
    def translation_scope
      (old_layout || layout)&.translation_scope.to_s
    end

    # What its Liquid can use (see Variables and DeliverCampaignService): itself,
    # the subscriber with its URL, and what the list's subscribers are (their
    # nuntiables), under their messengers' names
    def variable_roots
      types = list ? list.subscribers.where.not(nuntiable_type: nil).distinct.pluck(:nuntiable_type) : []
      types.map { |type| Variables.for_class(type) }.reduce(Variables.account, :merge)
        .merge("campaign" => CampaignDrop, "subscriber" => SubscriberDrop, "subscriber_url" => :string)
    end

    # It's sent to a list, and neither it nor its list is discarded
    def sendable?
      list.present? && !discarded? && !list.discarded?
    end

    private

    # From and the rest of DESIGN_ATTRIBUTES are edited in its editor's root; From not when the app decides it
    # (FromAddress)
    def design_attributes
      (from_by_app? ? {} : {"from" => :from}).merge(DESIGN_ATTRIBUTES.fetch(transport.to_s, {}))
    end

    # The Manage subscription block renders this link
    def subscription_link
      return if mjml.include?("{{ subscriber_url }}")

      errors.add(:base, "Add a Manage subscription block: subscribers of #{list.name} must be able to unsubscribe")
    end
  end
end
