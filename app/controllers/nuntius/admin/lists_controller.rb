# frozen_string_literal: true

require_dependency "nuntius/application_admin_controller"

module Nuntius
  module Admin
    class ListsController < ApplicationAdminController
      before_action :set_objects, except: [:index]

      def index
        @lists = Nuntius::List.visible.order(:name)
      end

      def new
        @list = Nuntius::List.new
        render :edit
      end

      def create
        @list = Nuntius::List.create(list_params)
        respond_with_saved @list
      end

      def show
        redirect_to :edit_admin_list, status: :see_other
      end

      def edit
      end

      def update
        @list.update(list_params)
        respond_with_saved @list
      end

      # Out of the table's views but Discarded, and not chosen for a campaign; its subscribers can still unsubscribe
      def discard
        @list.discard
        redirect_to admin_lists_path, status: :see_other
      end

      def undiscard
        @list.undiscard
        redirect_to edit_admin_list_path(@list), status: :see_other
      end

      private

      def set_objects
        @list = Nuntius::List.visible.find(params[:id]) if params[:id]
        @list ||= Nuntius::List.new
      end

      def list_params
        params.require(:list).permit(:name, :slug, :allow_unsubscribe, :description)
      end
    end
  end
end
