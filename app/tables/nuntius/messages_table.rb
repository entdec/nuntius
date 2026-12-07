# frozen_string_literal: true

module Nuntius
  class MessagesTable < Nuntius::ApplicationTable
    definition do
      model Nuntius::Message

      column(:to)
      column(:created_at)
      column(:last_sent_at)
      action :resend do
        link { |message| nuntius.resend_admin_message_path(message) }
        icon Nuntius.config.icons[:resend]
        link_attributes -> { {data: {"turbo-confirm": I18n.t("nuntius.tables.confirm.resend_message"), "turbo-method": :post}} }
        show ->(message) { true }
      end
      column(:open_count)
      column(:click_count)

      column(:campaign_id) do
        render do
          html do |message|
            link_to message.campaign.name, nuntius.edit_admin_campaign_path(message.campaign), class: Nuntius::ApplicationTable::LINK_CLASS if message.campaign
          end
        end
      end
      column(:template_id) do
        render do
          html do |message|
            next unless message.template
            # A message from a global template is the account's, the template isn't
            next message.template.description unless Nuntius::Template.visible.exists?(message.template.id)

            link_to message.template.description, nuntius.edit_admin_template_path(message.template), class: Nuntius::ApplicationTable::LINK_CLASS
          end
        end
      end
      column :nuntiable_type do
        internal true # Needed for related_object below
      end
      column :nuntiable_id do
        internal true # Needed for related_object below
      end
      column(:object) do
        render do
          html do |message|
            Nuntius::ApplicationTable.object_link(self, message.nuntiable)
          end
        end
      end
      column(:state)

      order created_at: :desc

      link { |message| nuntius.admin_message_path(message) }
    end

    private

    def scope
      @scope = Nuntius::Message.visible
      @scope = @scope.where(nuntiable_id: params[:nuntiable_id], nuntiable_type: params[:nuntiable_type]) if params[:nuntiable_id]
      @scope = @scope.where(template_id: params[:template_id]) if params[:template_id]
      @scope
    end
  end
end
