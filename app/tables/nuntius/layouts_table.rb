# frozen_string_literal: true

module Nuntius
  class LayoutsTable < Nuntius::ApplicationTable
    definition do
      model Nuntius::Layout

      column(:name)
      column(:description)
      action :delete do
        link { |layout| nuntius.admin_layout_url(layout) }
        icon Nuntius.config.icons[:delete]
        link_attributes -> { {data: {"turbo-confirm": I18n.t("nuntius.tables.confirm.delete_layout"), "turbo-method": :delete}} }
      end

      order name: :asc

      link { |layout| nuntius.edit_admin_layout_path(layout) }
    end

    private

    def scope
      @scope = Nuntius::Layout.visible
    end
  end
end
