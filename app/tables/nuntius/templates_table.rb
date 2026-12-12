# frozen_string_literal: true

module Nuntius
  class TemplatesTable < Nuntius::ApplicationTable
    definition do
      model Nuntius::Template

      column(:description)
      column(:enabled)
      column(:transport) do
        render do
          html { |template| t(template.transport, scope: "nuntius.transports", default: template.transport.to_s.humanize) }
        end
      end
      # Its layout, or the old layout it has until it's converted
      column(:layout_name) do
        attribute "coalesce((select name from nuntius_layouts where nuntius_layouts.id = nuntius_templates.layout_id), (select name from nuntius_old_layouts where nuntius_old_layouts.id = nuntius_templates.old_layout_id))"
      end
      column(:klass) do
        render do
          html { |template| template.klass_label }
        end
      end
      column(:event) do
        render do
          html { |template| template.event_label }
        end
      end
      column(:messages_count) do
        attribute "(select count(id) from nuntius_messages where nuntius_messages.template_id = nuntius_templates.id)"
        render do
          html do |template|
            link_to(template.messages_count, nuntius.admin_messages_path(template_id: template.id))
          end
        end
      end

      column(:global)

      # Its key, for the delete action: the app sends one with a key, so it stays. A column of its own in the event's
      # place when the app sends them all by key (config.triggers false; see initialize)
      internal(:key)

      action :duplicate do
        link { |template| nuntius.duplicate_admin_template_path(template) }
        icon Nuntius.config.icons[:duplicate]
        link_attributes data: {"turbo-method": :post}
      end

      action :discard do
        show ->(template) { template.discardable? }
        link { |template| nuntius.discard_admin_template_path(template) }
        icon Nuntius.config.icons[:discard]
        link_attributes -> { {data: {"turbo-confirm": I18n.t("nuntius.tables.confirm.discard_template"), "turbo-method": :post}} }
      end

      action :undiscard do
        show ->(template) { template.discarded? }
        link { |template| nuntius.undiscard_admin_template_path(template) }
        icon Nuntius.config.icons[:undiscard]
        link_attributes data: {"turbo-method": :post}
      end

      action :delete do
        show ->(template) { template.key.blank? }
        link { |template| nuntius.admin_template_path(template) }
        icon Nuntius.config.icons[:delete]
        link_attributes -> { {data: {"turbo-confirm": I18n.t("nuntius.tables.confirm.delete_template"), "turbo-method": :delete}} }
      end

      order description: :asc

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

      # Enabled ones, as a filter that can be taken off
      partial :enabled do
        filter :enabled do
          operator :is
          value true
        end
      end
      view :default do
        name -> { I18n.t("nuntius.tables.templates.views.all") }
        include :enabled
        include :kept
      end
      # The templates of each transport made from the new template's cards
      %w[mail sms push voice].each do |transport|
        view transport.to_sym do
          name -> { I18n.t(transport, scope: "nuntius.transports") }
          include :enabled
          include :kept

          filter :transport do
            operator :is
            value transport
          end
        end
      end

      view :discarded do
        name -> { I18n.t("nuntius.tables.templates.views.discarded") }
        filter :discarded_at do
          operator :isnt_empty
        end
      end

      link { |template| nuntius.edit_admin_template_path(template) }
    end

    # Without config.triggers every template is sent by the app, on demand: its event says nothing, its key what sends it
    def initialize(config = {})
      columns = self.class.definition[:columns]
      unless Nuntius.config.triggers
        columns = columns.each_with_object({}) do |(name, column), shown|
          next if name == :key
          if name == :event
            shown[:key] = columns[:key].merge(internal: false)
          else
            shown[name] = column
          end
        end
      end
      super(config.to_h.merge(columns:))
    end

    private

    def scope
      @scope = Nuntius::Template.visible
      @scope = @scope.where(layout_id: params[:layout_id]) if params[:layout_id].present?
      @scope
      # @scope = Nuntius::Template.visible.select("nuntius_templates.*, (select count(id) from nuntius_messages where nuntius_messages.template_id = nuntius_templates.id) as message_count")
    end
  end
end
