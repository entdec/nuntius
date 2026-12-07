# frozen_string_literal: true

require "csv"

module Nuntius
  class ImportSubscribersJob < ApplicationJob
    KNOWN_COLUMNS = %i[id first_name last_name email phone_number tags].freeze

    def perform(list, blob, user)
      blob.open do |io|
        import(list, io, user)
      end
    ensure
      blob.purge
    end

    def import(list, io, user)
      imported = 0
      failed = 0

      csv = text(io)
      CSV.parse(csv, headers: true, header_converters: :symbol, converters: ->(v) { v&.strip }, col_sep: column_separator(csv)) do |row|
        row_hash = row.to_h
        attrs = row_hash.slice(*KNOWN_COLUMNS)
        extra = row_hash.except(*KNOWN_COLUMNS).reject { |_, v| v.nil? }
        attrs[:metadata] = extra unless extra.empty?

        # By its id, else its email address: on the list already, it's updated rather than added again
        subscriber = (list.subscribers.find_by(id: attrs[:id]) if attrs[:id].present?) ||
          list.subscribers.with_email(attrs[:email]).first || list.subscribers.new
        subscriber.assign_attributes(attrs.except(:id))
        if subscriber.save
          imported += 1
        else
          failed += 1
        end
      end

      imported_subscribers(list, user, imported: imported, failed: failed, text: I18n.t("nuntius.admin.lists.subscribers.import.success", imported: imported, failed: failed))
    rescue CSV::MalformedCSVError => e
      imported_subscribers(list, user, error: e.message, text: I18n.t("nuntius.admin.lists.subscribers.import.invalid_csv", message: e.message))
    end

    # The result, for the app to tell the user who started the import, see "Your app's part" in the README
    def imported_subscribers(list, user, **result)
      ActiveSupport::Notifications.instrument("import_subscribers.nuntius", list: list, user: user, **result)
    end

    # The file as UTF-8 text: a blob opens in binary, and a CSV made for
    # Excel starts with a byte order mark, which CSV takes for part of the
    # first header and then refuses its quote
    def text(io)
      io.read.to_s.dup.force_encoding(Encoding::UTF_8).delete_prefix("﻿")
    end

    # The column separator, from the start of the CSV: naive, but works for most cases
    def column_separator(csv)
      csv[0, 128].include?(";") ? ";" : ","
    end
  end
end
