# frozen_string_literal: true

module Nuntius
  class MailTransport < BaseTransport
    # We split per email address, to allow easy resends
    # The From as the app holds it (config.mail_from), when it does
    def deliver(message)
      tos = message.to.to_s.split(/[\s;,]+/).compact_blank
      # Nowhere to send it
      return message.tap(&:no_recipient) if tos.empty?

      from = Nuntius.config.mail_from(message)
      message.from = from if from.present?

      premailer = Premailer.new(message.html, with_html_string: true)
      message.html = premailer.to_inline_css
      message.text = premailer.to_plain_text

      message.request_id = SecureRandom.uuid

      messages = []
      message.to = tos.first
      messages << message

      tos[1..].each do |to|
        # FIXME: Sadly this also duplicates the attachments
        new_message = message.deep_dup
        new_message.to = to
        new_message.attachments = message.attachments if message.attachments.present?

        messages << new_message
      end

      messages.each { |m| super(m) }

      messages.first
    end
  end
end
