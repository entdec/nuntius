# frozen_string_literal: true

module Nuntius
  class ListsTable < Nuntius::ApplicationTable
    definition do
      model Nuntius::List

      column(:name)
      column(:subscribers_count) do
        attribute "subscribers_count"
      end

      # Discarded ones only in their own view, where they're restored
      column(:discarded_at) do
        internal true
        filter
      end
      partial :kept do
        filter :discarded_at do
          operator :is_empty
        end
      end

      action :discard do
        show ->(list) { list.kept? }
        link { |list| nuntius.discard_admin_list_path(list) }
        icon Nuntius.config.icons[:discard]
        link_attributes -> { {data: {"turbo-confirm": I18n.t("nuntius.tables.confirm.discard_list"), "turbo-method": :post}} }
      end

      action :undiscard do
        show ->(list) { list.discarded? }
        link { |list| nuntius.undiscard_admin_list_path(list) }
        icon Nuntius.config.icons[:undiscard]
        link_attributes data: {"turbo-method": :post}
      end

      order name: :asc

      view :default do
        name -> { I18n.t("nuntius.tables.lists.views.all") }
        include :kept
      end
      view :discarded do
        name -> { I18n.t("nuntius.tables.lists.views.discarded") }
        filter :discarded_at do
          operator :isnt_empty
        end
      end

      link { |list| nuntius.edit_admin_list_path(list) }
    end

    private

    def scope
      @scope = Nuntius::List.visible
    end
  end
end
