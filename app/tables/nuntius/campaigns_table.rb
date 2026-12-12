# frozen_string_literal: true

module Nuntius
  class CampaignsTable < Nuntius::ApplicationTable
    definition do
      model Nuntius::Campaign

      column(:name)
      column(:transport)
      column(:state) do
        filter do
          collection -> { Nuntius::Campaign.state_machine.states.map(&:name).map(&:to_s) }
          multiple true
        end
      end

      column(:list_name) do
        attribute "nuntius_lists.name"
      end

      # Its layout, or the old layout it has until it's converted
      column(:layout_name) do
        attribute "coalesce((select name from nuntius_layouts where nuntius_layouts.id = nuntius_campaigns.layout_id), (select name from nuntius_old_layouts where nuntius_old_layouts.id = nuntius_campaigns.old_layout_id))"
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

      action :schedule do
        show ->(campaign) { campaign.transport != "sms" && campaign.can_schedule? }
        link { |campaign| nuntius.schedule_admin_campaign_path(campaign) }
        icon Nuntius.config.icons[:schedule]
        link_attributes data: {"turbo-confirm": t(".campaign_schedule_confirm"), "turbo-method": :post}
      end

      action :deschedule do
        show ->(campaign) { campaign.can_deschedule? }
        link { |campaign| nuntius.deschedule_admin_campaign_path(campaign) }
        icon Nuntius.config.icons[:deschedule]
        link_attributes data: {"turbo-method": :post}
      end

      action :cancel do
        show ->(campaign) { campaign.can_cancel? }
        link { |campaign| nuntius.cancel_admin_campaign_path(campaign) }
        icon Nuntius.config.icons[:cancel]
        link_attributes data: {"turbo-confirm": t(".campaign_cancel_confirm"), "turbo-method": :post}
      end

      action :duplicate do
        link { |campaign| nuntius.duplicate_admin_campaign_path(campaign) }
        icon Nuntius.config.icons[:duplicate]
        link_attributes data: {"turbo-method": :post}
      end

      action :discard do
        show ->(campaign) { campaign.discardable? }
        link { |campaign| nuntius.discard_admin_campaign_path(campaign) }
        icon Nuntius.config.icons[:discard]
        link_attributes -> { {data: {"turbo-confirm": I18n.t("nuntius.tables.confirm.discard_campaign"), "turbo-method": :post}} }
      end

      action :undiscard do
        show ->(campaign) { campaign.discarded? }
        link { |campaign| nuntius.undiscard_admin_campaign_path(campaign) }
        icon Nuntius.config.icons[:undiscard]
        link_attributes data: {"turbo-method": :post}
      end

      order name: :asc

      view :default do
        name -> { I18n.t("nuntius.tables.campaigns.views.open") }
        include :kept

        filter :state do
          operator :is
          value %w[draft scheduled]
        end
      end
      view :sent do
        name -> { I18n.t("nuntius.tables.campaigns.views.sent") }
        include :kept

        filter :state do
          operator :is
          value %w[sending sent]
        end
      end
      view :cancelled do
        name -> { I18n.t("nuntius.tables.campaigns.views.cancelled") }
        include :kept

        filter :state do
          operator :is
          value "cancelled"
        end
      end

      view :discarded do
        name -> { I18n.t("nuntius.tables.campaigns.views.discarded") }
        filter :discarded_at do
          operator :isnt_empty
        end
      end

      link { |campaign| nuntius.edit_admin_campaign_path(campaign) }
    end

    private

    def scope
      # A campaign without a list too (see Campaign#list)
      @scope = Nuntius::Campaign.visible.left_joins(:list)
    end
  end
end
