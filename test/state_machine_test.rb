# frozen_string_literal: true

require "test_helper"

class Nuntius::StateMachineTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  test "firing an event creates nuntius-events" do
    user = User.create!(name: "test", email: "test@example.com")
    Nuntius::Template.create!(description: "template2", klass: "User", transport: "mail", event: "active", to: "test@example.org", html: "Hello {{name}} - 10 days")

    assert_equal "pending", user.state

    perform_enqueued_jobs(only: [Nuntius::MessengerJob]) do
      User.transaction do
        user.activate!
      end
    end
    assert_performed_jobs 1

    assert_equal "active", user.state
    assert_equal 0, Nuntius::Event.count
  end

  test "firing an multiple event in multiple transaction creates nuntius-events " do
    user = User.create!(name: "test", email: "test@example.com")
    Nuntius::Template.create!(description: "template2", klass: "User", transport: "mail", event: "active", to: "test@example.org", html: "Hello {{name}} - 10 days")

    assert_equal "pending", user.state

    perform_enqueued_jobs(only: [Nuntius::MessengerJob]) do
      User.transaction do
        user.activate!
      end
      User.transaction do
        user.disable!
      end
      User.transaction do
        user.activate!
      end
      User.transaction do
        user.save!
      end
    end
    assert_performed_jobs 2

    assert_equal "active", user.state
    assert_equal 0, Nuntius::Event.count
  end

  test "firing multiple event in single transaction creates nuntius-events " do
    user = User.create!(name: "test", email: "test@example.com")
    Nuntius::Template.create!(description: "template2", klass: "User", transport: "mail", event: "active", to: "test@example.org", html: "Hello {{name}} - 10 days")

    assert_equal "pending", user.state

    perform_enqueued_jobs(only: [Nuntius::MessengerJob]) do
      User.transaction do
        user.activate!
        user.disable!
        user.activate!
        user.update!(name: "test user")
      end
    end
    assert_performed_jobs 1

    assert_equal "active", user.state
    assert_equal 0, Nuntius::Event.count
  end

  test "an event is dispatched once when the object is committed again while dispatching" do
    user = User.create!(name: "test", email: "test@example.com")
    Nuntius::Template.create!(description: "template2", klass: "User", transport: "mail", event: "active", to: "test@example.org", html: "Hello {{name}} - 10 days")

    # Like a job that saves the object while the messenger is still rendering its attachments
    nuntius_fire = Nuntius.method(:fire)
    committed_again = false
    Nuntius.stub(:fire, ->(*args, **kwargs) {
      if args.first == :active && !committed_again
        committed_again = true
        User.find(user.id).dispatch_nuntius_events
      end
      nuntius_fire.call(*args, **kwargs)
    }) do
      perform_enqueued_jobs(only: [Nuntius::MessengerJob]) do
        User.transaction do
          user.activate!
        end
      end
    end
    assert_performed_jobs 1
    assert_equal 0, Nuntius::Event.count
  end

  test "firing multiple event in single transaction multiple obj creates nuntius-events " do
    user = User.create!(name: "test", email: "test@example.com")
    report = Report.create!(name: "test report", email: "test@example.com")

    Nuntius::Template.create!(description: "template2", klass: "User", transport: "mail", event: "active", to: "test@example.org", html: "Hello {{name}} - 10 days")

    assert_equal "pending", user.state

    perform_enqueued_jobs(only: [Nuntius::MessengerJob]) do
      User.transaction do
        user.activate!
        user.disable!
        report.activate!
        user.activate!
        user.update!(name: "test user")
      end
    end
    assert_performed_jobs 1

    assert_equal "active", user.state
    assert_equal 0, Nuntius::Event.count
  end

  test "firing multiple event in single transaction multiple obj and templates nuntius-events " do
    user = User.create!(name: "test", email: "test@example.com")
    report = Report.create!(name: "test report", email: "test@example.com")

    Nuntius::Template.create!(description: "template2", klass: "User", transport: "mail", event: "active", to: "test@example.org", html: "Hello {{name}} - 10 days")
    Nuntius::Template.create!(description: "template2", klass: "Report", transport: "mail", event: "active", to: "test@example.org", html: "Hello {{name}} - 10 days")

    assert_equal "pending", user.state

    perform_enqueued_jobs(only: [Nuntius::MessengerJob]) do
      User.transaction do
        user.activate!
        user.disable!
        report.activate!
        user.activate!
        user.update!(name: "test user")
      end
    end
    assert_performed_jobs 2

    assert_equal "active", user.state
    assert_equal 0, Nuntius::Event.count
  end
end

# With config.triggers off, a transition sends nothing
class Nuntius::StateMachineTriggersOffTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper
  include TriggersOff

  setup do
    @user = User.create!(name: "test", email: "test@example.com")
    Nuntius::Template.create!(description: "template2", klass: "User", transport: "mail", event: "active", to: "test@example.org", html: "Hello")
    Nuntius::Template.update_all(event: "active")
  end

  test "a transition sends nothing" do
    perform_enqueued_jobs(only: [Nuntius::MessengerJob]) do
      User.transaction { @user.activate! }
    end

    assert_performed_jobs 0
    assert_equal 0, Nuntius::Event.count
  end

  test "an event recorded before is dropped, not sent" do
    Nuntius::Event.create!(transitionable_type: "User", transitionable_id: @user.id, transition_to: "active", transition_attribute: "state", transition_event: "activate", transition_from: "pending")

    perform_enqueued_jobs(only: [Nuntius::MessengerJob]) { @user.dispatch_nuntius_events }

    assert_performed_jobs 0
    assert_equal 0, Nuntius::Event.count
  end
end
