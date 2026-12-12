# frozen_string_literal: true

module Nuntius
  class SubscribersTable < Nuntius::ApplicationTable
    definition do
      model Nuntius::Subscriber

      column(:list_id) do
        internal true
        filter
      end

      column :first_name do
        internal true
      end
      column :last_name do
        internal true
      end
      column :nuntiable_type do
        internal true # Needed for related_object below
      end
      column :nuntiable_id do
        internal true # Needed for related_object below
      end
      column(:name) do
        # Searched by the names it keeps itself (a linked object's aren't in SQL)
        attribute "concat_ws(' ', nuntius_subscribers.first_name, nuntius_subscribers.last_name)"
        render do
          html do |subscriber|
            subscriber.name
          end
        end
      end
      column(:email)
      column(:phone_number)
      column(:unsubscribed_at)
      column(:test_recipient)
      column(:tags) do
        render do
          html do |subscriber|
            Array(subscriber.tags).join(",")
          end
        end
      end

      # What an import's extra columns made, searched along
      column(:metadata) do
        sortable false
        render do
          html do |subscriber|
            (subscriber.metadata || {}).map { |key, value| "#{key}: #{value}" }.join(", ")
          end
        end
      end

      column(:object) do
        render do
          html do |subscriber|
            Nuntius::ApplicationTable.object_link(self, subscriber.nuntiable)
          end
        end
      end

      action :unsubscribe do
        show ->(subscriber) { subscriber.unsubscribed_at.nil? }
        link { |subscriber| nuntius.unsubscribe_admin_list_subscriber_path(subscriber.list_id, subscriber) }
        icon Nuntius.config.icons[:unsubscribe]
        link_attributes -> { {data: {"turbo-confirm": I18n.t("nuntius.tables.confirm.unsubscribe_subscriber"), "turbo-method": :post}} }
      end

      action :resubscribe do
        show ->(subscriber) { subscriber.unsubscribed_at.present? }
        link { |subscriber| nuntius.resubscribe_admin_list_subscriber_path(subscriber.list_id, subscriber) }
        icon Nuntius.config.icons[:resubscribe]
        link_attributes data: {"turbo-method": :post}
      end

      view :default do
        name -> { I18n.t("nuntius.tables.subscribers.views.subscribed") }
        filter :unsubscribed_at do
          operator :is_empty
        end
      end
      view :unsubscribed do
        name -> { I18n.t("nuntius.tables.subscribers.views.unsubscribed") }
        filter :unsubscribed_at do
          operator :isnt_empty
        end
      end

      link { |subscriber| nuntius.edit_admin_list_subscriber_path(subscriber, list_id: subscriber.list) }
    end

    private

    def scope
      @scope = Nuntius::Subscriber.where(list: Nuntius::List.visible)
      @scope = @scope.where(list_id: params[:list_id]) if params[:list_id].present?
      @scope
    end
  end
end
