# frozen_string_literal: true

require_dependency "nuntius/application_admin_controller"

module Nuntius
  module Admin
    class TemplatesController < ApplicationAdminController
      include Nuntius::EmailDesignParams

      # When and to whom a template sends, which config.triggers false leaves out
      WHEN_PARAMS = %i[auto_description event based_on timestamp direction interval interval_amount interval_unit recurrence timebased_limit to].freeze

      before_action :set_objects, except: [:index]

      def index
        @templates = Nuntius::Template.visible.order(:description)
        @customizable = Nuntius::Template.customizable_for(Nuntius.config.current_account).order(:description) if Nuntius.config.current_account
      end

      # An account's own version of a global template sent by key (Template#customize_for), in its first layout, to
      # edit: sent instead of the global one
      def customize
        template = Nuntius::Template.customizable_for(Nuntius.config.current_account).find(params[:id])
        layout = @layouts.first
        return redirect_to(admin_templates_path, alert: t(".no_layout"), status: :see_other) if template.email? && layout.nil?

        redirect_to edit_admin_template_path(template.customize_for(Nuntius.config.current_account, layout:)), status: :see_other
      end

      # What to send, and for an email which layout to start from, as cards
      # (new.html.slim); once chosen, the editor for a new template, which its
      # first save creates. Only one to choose from is chosen already.
      def new
        @transports = helpers.nuntius_transports
        transport = params[:transport].presence_in(@transports) || (@transports.first if @transports.one?)
        layout = @layouts.find_by(id: params[:layout_id]) || (@layouts.first if @layouts.one?)
        if transport.nil? || (transport == "mail" && layout.nil?)
          @transport = transport
          return render(:new)
        end

        @template = Nuntius::Template.new(transport: transport, layout: (layout if transport == "mail"))
        @template.start_design
        # Back to the choice it was made from, when there was one
        @back_path = if transport == "mail" && @layouts.many?
          new_admin_template_path(transport: "mail")
        elsif @transports.many?
          new_admin_template_path
        end
        render :edit
      end

      def create
        @template = Nuntius::Template.new(template_params)
        assign_design
        @template.save(context: :admin)
        respond_with_saved @template
      end

      def edit
        @template = Nuntius::Template.visible.find(params[:id])
      end

      def show
        redirect_to :edit_admin_template, status: :see_other
      end

      def update
        @template = Nuntius::Template.visible.find(params[:id])
        @template.assign_attributes(template_params)
        assign_design
        # Images uploaded on the Media tab
        images = Array(params.dig(:template, :images)).compact_blank
        @template.images.attach(images) if @template.save(context: :admin) && images.any?
        respond_with_saved @template
      end

      # Converts a template with an old layout into the email editor
      def convert
        @template = Nuntius::Template.visible.find(params[:id])
        layout = @layouts.find_by(id: params.dig(:template, :layout_id))
        if Nuntius::TemplateConversion.new(@template, layout).convert
          redirect_to edit_admin_template_path(@template), notice: t(".converted"), status: :see_other
        else
          render :edit, status: :unprocessable_entity
        end
      end

      # The preview in the editor of an SMS, Push, Teams, Slack or Voice
      # template, with sample values (TemplatePreview)
      def preview
        template = Nuntius::Template.new(params.require(:template).permit(:transport, :klass, :text, :payload))
        render json: Nuntius::TemplatePreview.new(template).to_h
      end

      # A copy to change into another template, not enabled yet
      def duplicate
        template = Nuntius::Template.visible.find(params[:id])
        redirect_to edit_admin_template_path(template.duplicate), notice: t(".duplicated"), status: :see_other
      end

      # Out of the table's views but Discarded, and not sent; not one the app sends by key
      def discard
        Nuntius::Template.visible.find(params[:id]).discard
        redirect_to admin_templates_path, status: :see_other
      end

      def undiscard
        template = Nuntius::Template.visible.find(params[:id])
        template.undiscard
        redirect_to edit_admin_template_path(template), status: :see_other
      end

      def destroy
        @template = Nuntius::Template.visible.find(params[:id])
        @template.destroy
        respond_with_destroyed @template, admin_templates_path
      end

      private

      # What its editor submits: the email editor's, or the message editor's document
      def assign_design
        if @template.email?
          assign_email_design(@template, :template)
        elsif @template.message_design? && (document = params.dig(:template, :design_json)).present?
          @template.assign_message_design(document)
        end
      end

      def set_objects
        @layouts = Nuntius::Layout.visible
      end

      def template_params
        permitted = %i[enabled auto_description klass event based_on timestamp direction interval interval_amount interval_unit recurrence timebased_limit transport description payload from from_local to subject layout_id html text link_tracking open_tracking]
        permitted << :global if Nuntius.config.can_create_global
        # What it sends is chosen when it's made (see new)
        permitted.delete(:transport) if @template&.persisted?
        # Old layouts read their values from the template's metadata
        permitted << :metadata_yaml if @template&.old_layout
        # What the app sends one with a key by stays: its class, when it's sent, global and enabled
        permitted -= %i[klass event based_on timestamp direction interval interval_amount interval_unit recurrence global enabled] if @template&.key.present?
        # Without config.triggers a template has no when or whom (see Template#compose_event)
        return params.require(:template).permit(*(permitted - WHEN_PARAMS)) unless Nuntius.config.triggers

        params.require(:template).permit(*permitted, conditions: [:match, rules: %i[variable operator value value_to]])
      end
    end
  end
end
