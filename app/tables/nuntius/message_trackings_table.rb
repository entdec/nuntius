# frozen_string_literal: true

module Nuntius
  class MessageTrackingsTable < Nuntius::ApplicationTable
    model Nuntius::MessageTracking

    column(:url)
    column(:count)
    column(:updated_at)

    order updated_at: :desc

    private

    def scope
      @scope = Nuntius::MessageTracking.where(message_id: Nuntius::Message.visible.where(id: params[:message_id]))
    end
  end
end
