# frozen_string_literal: true

module Nuntius
  class Subscriber < ApplicationRecord
    include Nuntius::Concerns::Yamlify

    belongs_to :list, counter_cache: :subscribers_count
    belongs_to :nuntiable, polymorphic: true, optional: true

    # An email address is stored in lowercase, and is on a list once (a unique index on LOWER(email))
    normalizes :email, with: ->(email) { email.strip.downcase.presence }
    validate :email_once_per_list
    # An address, when one is given or changed (one stored before stays, so it can still unsubscribe)
    validate :email_an_address, if: :will_save_change_to_email?

    scope :subscribed, -> { where(unsubscribed_at: nil) }
    # Who receives a campaign's test messages (see Campaign#send_test)
    scope :test_recipients, -> { subscribed.where(test_recipient: true) }

    yamlify :metadata

    # The importer's resource key in arcie-rails' routes (the model's param key and the importer's name)
    ARCIE_RESOURCE = "subscriber-list"

    # Imports into a list with arcie-rails, when config.subscribers_import is :arcie. A row goes into
    # the list (the target) and is matched by its email; its columns other than those allowed go into metadata.
    # Declared again, it replaces the importer.
    def self.declare_arcie_importer
      unless defined?(Arcie::Rails::Definition) && Arcie::Rails::Definition.method_defined?(:target_scope)
        raise "config.subscribers_import = :arcie needs arcie-rails 0.1 or later (importers with a target_scope)"
      end

      arcie_importable :list,
        target_scope: -> { Nuntius::List.visible.kept },
        scope: ->(list) { list.subscribers },
        allow: %i[first_name last_name email phone_number tags],
        unique_by: [%i[list_id email]],
        extra_attributes_store: :metadata,
        label: -> { I18n.t("nuntius.imports.subscribers") },
        after_import: ->(inserted:, updated:, target:) { Nuntius::List.reset_counters(target.id, :subscribers) if target }
    end

    declare_arcie_importer if Nuntius.config.subscribers_import == :arcie

    def name
      [first_name, last_name].compact.join(" ").presence || email
    end

    def first_name
      return nuntiable.first_name if nuntiable.respond_to?(:first_name)

      super
    end

    def last_name
      return nuntiable.last_name if nuntiable.respond_to?(:last_name)

      super
    end

    def email
      return nuntiable.email if nuntiable.respond_to?(:email)

      super
    end

    # The subscriber's page, where they manage their subscription; the
    # Manage subscription block links to it.
    def url(message)
      Nuntius::Engine.routes.url_helpers.subscriber_url(self, host: Nuntius.config.host(message), protocol: "https")
    end

    # The list's subscriber with this email address, whatever its case
    def self.with_email(email)
      email.to_s.strip.empty? ? none : where("LOWER(nuntius_subscribers.email) = ?", email.to_s.strip.downcase)
    end

    def unsubscribe_link(campaign, message)
      Nuntius::Engine.routes.url_helpers.unsubscribe_subscriber_url(self, host: Nuntius.config.host(message), protocol: "https")
    end

    private

    # By the email it keeps itself (email is its nuntiable's when it has one)
    def email_an_address
      errors.add(:email, :invalid) if self[:email].present? && !URI::MailTo::EMAIL_REGEXP.match?(self[:email])
    end

    def email_once_per_list
      return if self[:email].blank? || list_id.nil?
      return unless Subscriber.where(list_id:).with_email(self[:email]).where.not(id:).exists?

      errors.add(:email, :taken)
    end
  end
end
