# frozen_string_literal: true

module Nuntius
  module Concerns
    # A template's or campaign's From, when the app decides whom an account's emails are from
    # (config.from_domain, config.fixed_from): at its account's domain, of which only the part before the @ is
    # chosen (from_local), or one fixed address, not chosen at all. Then the editor's root has no From.
    module FromAddress
      extend ActiveSupport::Concern

      # The domain its From is at, when the app says one
      def from_domain = (Nuntius.config.from_domain(from_account) if from_account)

      # The one From the app gives its account, when it gives one
      def fixed_from = (Nuntius.config.fixed_from(from_account) if from_account)

      # Whether the app decides its From, rather than its editor
      def from_by_app? = from_domain.present? || fixed_from.present?

      # Its From's part before the @
      def from_local
        address = from.to_s[/<([^>]+)>/, 1] || from.to_s
        address.split("@").first.to_s.strip.presence
      end

      # Its From as the part before the @ at its domain; empty, none (the app's sender)
      def from_local=(local)
        return unless from_domain.present?

        local = local.to_s.strip.split("@").first.to_s.strip
        self.from = local.presence && "#{local}@#{from_domain}"
      end

      private

      # Its account, or a new one's to be (Owned gives it the current account when it's validated)
      def from_account = account || Nuntius.config.current_account
    end
  end
end
