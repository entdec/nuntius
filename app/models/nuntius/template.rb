# frozen_string_literal: true

module Nuntius
  class Template < ApplicationRecord
    include Nuntius::Concerns::Owned
    include Nuntius::Concerns::Yamlify
    include Nuntius::Concerns::EmailDesigned
    include Nuntius::Concerns::Conditional
    include Nuntius::Concerns::FromAddress
    include Discard::Model

    before_discard { throw :abort unless discardable? }

    belongs_to :old_layout, class_name: "Nuntius::OldLayout", optional: true
    belongs_to :layout, optional: true
    validates_same_account :layout
    has_many :messages, class_name: "Nuntius::Message", dependent: :nullify

    attribute :transport, default: -> { Nuntius.config.default_transport }

    # The event of a template sent on demand: by the app, when someone asks for
    # it (see deliver_to), not by an event or a time
    ON_DEMAND = "on_demand"

    # The template form's parts of the event and interval (see compose_event):
    # based on an event, or on time: a timestamp it's before or after, or on demand
    INTERVAL_UNITS = %w[minutes hours days weeks months].freeze
    attribute :based_on, :string
    attribute :timestamp, :string
    attribute :direction, :string
    attribute :interval_amount, :string
    attribute :interval_unit, :string
    # Without config.triggers every template is sent on demand
    before_validation :compose_event, if: -> { self[:based_on].present? || !Nuntius.config.triggers }

    LIQUID_TAGS = /{%(?:(?!%}).)*%}|{{(?:(?!}}).)*}}/

    validates :description, presence: true
    # What the app sends it by (Nuntius.deliver); set by the app, not in the admin
    validates :key, uniqueness: {scope: :account_id}, allow_nil: true
    # The app sends it, so it stays; an account's own of a global one may go, the global one sent again
    before_destroy do
      next if key.blank? || (!global && Template.where(key:, enabled: true).global.where.not(id:).exists?)

      errors.add(:base, :sent_by_key, key:)
      throw :abort
    end
    validates :from, liquid: true
    validates :to, liquid: true
    validates :subject, liquid: true
    validates :html, liquid: true
    validates :text, liquid: true

    validates :event, presence: true
    validates :event, format: {with: /.+#.+/}, if: ->(t) { t.klass == "Custom" && !t.on_demand? }
    validates :interval, format: {allow_blank: true, with: /\A[0-9]+\s(month|week|day|hour|minute)s?\z/}
    validates :recurrence, inclusion: {in: Timestamp::RECURRENCES.keys, allow_blank: true}
    validates :timebased_limit, numericality: {only_integer: true, greater_than: 0, allow_nil: true}

    # A global template is used for every account, not only for its own
    scope :global, -> { where(global: true) }
    scope :on_demand, -> { where(event: ON_DEMAND) }
    # The templates an account sends with: its own and the global ones
    scope :available_to, ->(account) { owned_by(account).or(global) }

    # The template the app sends by a key, for an account: its own enabled
    # one, else the global one; for a key in config.global_only_keys only
    # the global one
    def self.for_key(key, account)
      keyed = where(key: key.to_s, enabled: true).kept
      own = keyed.owned_by(account).first if account && Nuntius.config.global_only_keys.map(&:to_s).exclude?(key.to_s)
      own || keyed.global.first
    end

    # The global templates sent by key an account may have its own of (for_key then sends that one): not one of
    # config.global_only_keys, nor one it has already
    def self.customizable_for(account)
      own_keys = owned_by(account).where.not(key: nil).select(:key)
      global.where.not(key: [nil, *Nuntius.config.global_only_keys.map(&:to_s)]).where.not(key: own_keys).where.not(account_id: account.id)
    end

    # An account's own copy of a global template sent by key, in a layout of its own: what it says, with the key, so
    # it's sent instead (for_key)
    def customize_for(account, layout: nil)
      copy = Template.new(attributes.slice(*%w[klass event transport description from to subject preview_text html text mjml json payload metadata
        link_tracking open_tracking key]).compact)
      copy.assign_attributes(account:, global: false, enabled: true, auto_description: false, layout: email? ? layout : nil)
      copy.save!
      copy
    end

    # What it is, under another description, to change into another template: not enabled, so the event it's sent on
    # doesn't send both, and without a key, which only one has. Its images and translations come along.
    def duplicate
      copy = Template.new(attributes.except(*%w[id key enabled discarded_at auto_description description converted_from created_at updated_at]))
      copy.assign_attributes(description: I18n.t("nuntius.duplicate.name", name: description), enabled: false, auto_description: false)
      # A global one's copy is the account's own
      copy.account = Nuntius.config.current_account || account
      copy.global = false if copy.account_id != account_id
      copy.save!(validate: false)
      copy.images.attach(images.map(&:blob)) if images.attached?
      Translations.copy(account_id, translation_scope, copy.translation_scope)
      copy
    end

    # The app sends one with a key, so it stays in sight
    def discardable?
      kept? && key.blank?
    end

    yamlify :metadata

    after_update :move_translations, if: -> { (saved_changes.keys & %w[old_layout_id layout_id klass event transport description]).any? }

    # Where a drop (or hash) in its To is sent to, by transport (see addressees)
    ADDRESS_ATTRIBUTES = {"mail" => "email", "sms" => "phone_number", "voice" => "phone_number"}.freeze

    # Besides From and To, what its editor's root has of it, by transport
    # (app/javascript/nuntius/blocks/email.js and kits/messages.js)
    DESIGN_ATTRIBUTES = {
      "mail" => {"linkTracking" => :link_tracking, "openTracking" => :open_tracking},
      "sms" => {"text" => :text},
      "push" => {"text" => :text, "payload" => :payload},
      "teams" => {"text" => :text, "payload" => :payload},
      "slack" => {"text" => :text, "payload" => :payload},
      "voice" => {"text" => :text}
    }.freeze

    # The messages it sends: one for each addressee in its To (see addressees),
    # rendered with the addressee as `to`. account is the account they're sent
    # for, by default the template's own, and `account` in its Liquid unless
    # the assigns have one. to and from, Liquid as its own To and From, send
    # it to others or from another than it says (an automation's step sending
    # it: whom to is the step's).
    def new_messages(object, assigns = {}, params = {}, account: self.account, to: nil, from: nil, source: nil)
      locale_proc = Nuntius::BaseMessenger.messenger_for_obj(object).locale
      locale = instance_exec(object, &locale_proc) if locale_proc
      locale = params[:locale].to_sym if params[:locale]

      addressees(assigns, locale, to.presence || self.to).map do |address, recipient|
        message = Nuntius::Message.new(template: self, account: account, transport: transport, to: address, source: source)
        message.nuntiable = object unless object.is_a? Hash

        message_assigns = {"account" => account}.compact.merge(assigns).merge("to" => recipient)
        options = {registers: {"template" => self, "message" => message}}

        message.from = render(:from, message_assigns, locale, options, source: from.presence || self.from).split(",").reject(&:empty?).join(",")
        message.subject = render(:subject_to_send, message_assigns, locale, options)
        message.html = render(:html, message_assigns, locale, options.merge(layout: old_layout&.data))
        # Without preview text of its own, an inbox shows the start of its content, not its layout's first line
        message.html = Preheader.add(message.html, (render(:html, message_assigns, locale, options) if old_layout)) if transport == "mail"
        message.text = render(:text, message_assigns, locale, options)
        message.payload = render(:payload, message_assigns, locale, options)

        message
      end
    end

    # The first of its messages: deprecated, see new_messages
    def new_message(...)
      Nuntius::Deprecator.new.deprecation_warning("Template#new_message",
        "use Template#new_messages, which gives a message for each addressee")
      new_messages(...).first
    end

    # Whom its To (or another To given) sends to, as [address, to] pairs, where to is what a message
    # to the address renders with as `to`. A To of a single variable, like
    # {{ order.contacts }}, can give drops or hashes (or a list of them): each
    # is an addressee, at its address attribute for the transport (see
    # ADDRESS_ATTRIBUTES), and is the message's `to`. Otherwise each of the
    # comma separated addresses the To renders to is one, and is its `to`.
    def addressees(assigns, locale, to = self.to)
      value = to_value(assigns, locale, to)
      value = render(:to, assigns, locale, source: to) unless value.present? && !value.is_a?(String)

      Array.wrap(value).flat_map do |to|
        to = to.to_liquid
        if to.is_a?(Hash) || to.is_a?(Liquid::Drop)
          address = address_of(to)
          address.present? ? [[address, to]] : []
        else
          to.to_s.split(",").map(&:strip).reject { |address| address.empty? || address == "Liquid error internal" }.map { |address| [address, address] }
        end
      end
    end

    # Moves templates from Nuntius 1's events to triggers (Triggers), for an
    # app's data migration: a state machine event to the one state it goes to
    # (ship to shipped), a life cycle's to its name now (create to created),
    # and those the app renames itself, by class (its subclasses' too) and
    # event:
    #
    #   Nuntius::Template.move_to_triggers!("Order" => {"remind" => "reminded"})
    #
    # Gives the templates it left, with why: an event that goes to several
    # states or stays in its own, or isn't a trigger. Saved without
    # validating, so their translations move along.
    def self.move_to_triggers!(renames = {})
      renames = renames.to_h { |klass, events| [klass.to_s, events.to_h.transform_keys(&:to_s).transform_values(&:to_s)] }
      left = []
      unscoped.where.not(klass: [nil, "", "Custom"]).where.not(event: [nil, "", ON_DEMAND]).find_each do |template|
        model = template.klass.safe_constantize
        next unless model.is_a?(Class)

        name = template.event.to_s
        names = model.ancestors.select { |ancestor| ancestor.is_a?(Class) && ancestor.name }.map(&:name)
        renamed = names.lazy.filter_map { |each| renames.dig(each, name) }.first
        messenger = BaseMessenger.messenger_for_class(template.klass)
        next if renamed.nil? && messenger.events(template.klass).map(&:to_s).include?(name)

        trigger = renamed || Triggers::OLD_LIFE_CYCLE[name.to_sym]&.to_s
        unless trigger
          event = Triggers.state_machine_event(model, name)
          targets = event ? Triggers.targets(event) : []
          if targets.one?
            trigger = targets.first.to_s
          else
            left << [template, event ? (targets.any? ? :several_states : :no_other_state) : :not_a_trigger]
            next
          end
        end

        template.event = trigger
        template.save!(validate: false)
      end
      left
    end

    # A class templates are sent for, by its name for people
    def self.klass_label(name)
      return I18n.t("nuntius.templates.custom") if name == "Custom"

      model = name.to_s.safe_constantize
      model.respond_to?(:model_name) ? model.model_name.human : name.to_s
    end

    def klass_label
      self.class.klass_label(klass)
    end

    # Its event by its name for people (see BaseMessenger.event_label)
    def event_label
      messenger ? messenger.event_label(event, klass) : event
    end

    # Whether it's sent by TimebasedEventsJob (see BaseMessenger.timebased)
    def timebased
      messenger&.timebased(event, klass)
    end

    def based_on
      return super if super
      return "on_demand" if on_demand?

      (event.present? && timebased) ? "time" : "event"
    end

    def on_demand?
      event == ON_DEMAND
    end

    # Sends it to the object now, through the object's messenger as an event
    # would: with its conditions, to the addressees its To gives. For a template
    # sent on demand, which the app sends when someone asks for it. Returns the
    # messages it sent: none when its conditions aren't met or its To is empty.
    #
    # Who sends it can say whom it goes to and from whom instead (to, from:
    # Liquid as its own To and From), and leave its conditions out (an
    # automation, whose steps are the conditions):
    #
    #   template.deliver_to(contract, to: "{{ contract.contact }}", from: "sponsors@svbaarn.nl", conditions: false)
    def deliver_to(object, params = {}, to: nil, from: nil, conditions: true, source: nil)
      BaseMessenger.messenger_for_obj(object).new(object, event, params).dispatch([self], to:, from:, conditions:, source:)
    end

    # At most how many messages it sends in a run of TimebasedEventsJob: its
    # own timebased_limit, or config.timebased_limit
    def send_limit
      timebased_limit || Nuntius.config.timebased_limit
    end

    # Whether it's due on a day (a date, or with a recurrence) rather than in
    # an hour; nil when it isn't time based
    def due_today?
      messenger&.timestamp_for(event, klass)&.daily?(self)
    end

    # How many it would send to now, at most one more than its limit; for a
    # date (or with a recurrence) today, also before the send hour. Nil when
    # it isn't time based.
    def due_count
      timestamp = messenger&.timestamp_for(event, klass)
      return unless timestamp && interval.present?

      at = Time.current
      at = [at, at.change(hour: Nuntius.config.timebased_send_hour)].max if timestamp.daily?(self)
      messenger.timebased_recipients(self, at: at, max: send_limit + 1).size
    end

    # The timestamp of a time based template
    def timestamp
      super || messenger&.timestamp_for(event, klass)&.name
    end

    def direction
      super || (event.to_s.start_with?("after") ? "after" : "before")
    end

    def interval_amount
      super || interval.to_s.split(" ").first
    end

    def interval_unit
      super || interval.to_s.split(" ").second&.pluralize || "days"
    end

    # What its Liquid can use (see Variables): the object it's sent for, under
    # its messenger's name for it (none for Custom), what its event is sent
    # with besides it (the messenger's describe), and itself. For another
    # class, what it would be (the form, before the class is saved).
    def variable_roots(klass = self.klass)
      Variables.account.merge(Variables.for_class(klass)).merge(Variables.for_event(klass, event)).merge("template" => TemplateDrop)
    end

    # The scope of the keys starting with a dot that its Liquid translates
    # (see I18nStore): its layout's, then its class, event, transport and
    # description. When it changes, its translations move along (see
    # Translations.move).
    def translation_scope
      Template.translation_scope(old_layout || layout, klass, event, transport, description)
    end

    def self.translation_scope(layout, klass, event, transport, description)
      scope = []
      scope << layout.translation_scope if layout
      scope << klass.to_s.underscore.tr("/", "_")
      scope << event
      scope << transport
      scope << description.underscore.gsub(/[^a-z]+/, "_") if description
      scope.join(".")
    end

    # Trix correctly escapes the HTML, but for liquid this is not what we need.
    # This replaces html-entities within the liquid tags ({%...%} and {{...}})
    def html=(html)
      html_unescaped_liquid = html.gsub(LIQUID_TAGS) do |m|
        CGI.unescape_html(m)
      end
      write_attribute :html, html_unescaped_liquid if html
    end

    def interval_duration
      unless interval.blank?
        number, type = interval.split(" ")
        number = number.to_i

        return number.public_send(type) if number.respond_to?(type)
      end

      0.seconds
    end

    def interval_time_range
      return 0.seconds..0.seconds if interval.blank?

      start = if event.start_with?("before")
        interval_duration.after
      else
        interval_duration.ago
      end

      (start - 1.hour)..start
    end

    private

    # From, To and the rest of DESIGN_ATTRIBUTES are edited in its editor's root;
    # To not without config.triggers, where whom it goes to is the sender's, and From not when the app decides it
    # (FromAddress)
    def design_attributes
      recipient = Nuntius.config.triggers ? {"to" => :to} : {}
      sender = from_by_app? ? {} : {"from" => :from}
      sender.merge(recipient).merge(DESIGN_ATTRIBUTES.fetch(transport.to_s, {}))
    end

    def move_translations
      layout = OldLayout.find_by(id: old_layout_id_before_last_save) || Layout.find_by(id: layout_id_before_last_save)
      before = Template.translation_scope(layout, klass_before_last_save, event_before_last_save, transport_before_last_save, description_before_last_save)
      Translations.move(account_id, before, translation_scope)
    end

    def messenger
      return if klass.blank? || klass == "Custom" || !klass.safe_constantize

      BaseMessenger.messenger_for_class(klass)
    end

    # From the form's parts: an event has no interval or recurrence; a time
    # before_ or after_ its timestamp, an interval and a recurrence; on demand
    # is its own event, without either
    def compose_event
      if based_on == "on_demand" || !Nuntius.config.triggers
        self.event = ON_DEMAND
        self.interval = nil
        self.recurrence = nil
        return
      end
      if based_on == "event"
        self.interval = nil
        self.recurrence = nil
        return
      end
      return if timestamp.blank?

      self.event = "#{direction}_#{timestamp}"
      self.interval = "#{interval_amount.to_i} #{interval_unit}" if INTERVAL_UNITS.include?(interval_unit) && interval_amount.present?
    end

    # What a To of only one variable (with filters) is, unrendered: nil for
    # anything else, or when evaluating it fails (render it instead)
    def to_value(assigns, locale, to = self.to)
      nodes = Liquid::Template.parse(to.to_s).root.nodelist.reject { |node| node.is_a?(String) && node.strip.empty? }
      return unless nodes.one? && nodes.first.is_a?(Liquid::Variable)

      context = Liquid::Context.build(environments: [assigns.merge("template" => self).stringify_keys], registers: {"template" => self})
      I18n.with_locale(locale) { nodes.first.render(context) }
    rescue => e
      Nuntius.config.logger.call.warn "Can't evaluate the To of template #{id}: #{e.message}"
      nil
    end

    def address_of(to)
      attribute = ADDRESS_ATTRIBUTES[transport.to_s]
      return unless attribute

      value = to.is_a?(Hash) ? to.stringify_keys[attribute] : to.invoke_drop(attribute)
      value.to_s.strip
    end

    # An attribute rendered, or source given in its place (another To or From)
    def render(attr, assigns, locale, options = {}, source: send(attr))
      I18n.with_locale(locale) do
        if attr == :payload
          YAML.safe_load(::Liquidum.render(source, {assigns: assigns.merge("template" => self), registers: {"template" => self}}.merge(options)))
        elsif attr == :html && email_design?
          # Already a whole email: only Liquid is left to render
          ::Liquidum.render(source, {assigns: assigns.merge("template" => self), registers: {"template" => self}}.merge(options.except(:layout)))
        elsif attr == :html
          ::Liquidum.render(source, {filter: "markdown", assigns: assigns.merge("template" => self), registers: {"template" => self}}.merge(options))
        else
          ::Liquidum.render(source, {assigns: assigns.merge("template" => self), registers: {"template" => self}}.merge(options))
        end
      end
    end
  end
end
