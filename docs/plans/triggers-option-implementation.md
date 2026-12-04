# `config.triggers` Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** With `Nuntius.config.triggers = false`, templates and campaigns are content only: nothing sends them by an event, a time or conditions, and the admin doesn't offer those.

**Architecture:** One configuration option, read where a template is saved (event becomes `on_demand`), where Nuntius sends by itself (`Nuntius.fire`, the outbox, `TimebasedEventsJob`), where conditions are checked (`BaseMessenger#dispatch`/`#sends?`, `DeliverCampaignService`), and in the admin's views and the email editor's root. With the option on (the default) nothing changes.

**Tech Stack:** Rails engine, Minitest, TessEdit editor JS (node tests).

**Spec:** `docs/plans/triggers-option.md`

## Global Constraints

- `option :triggers, default: true` in `lib/nuntius/configuration.rb`; a plain value, not a proc.
- With `true`, behaviour and existing tests are unchanged.
- Nothing stored is changed or migrated: a template's event (but on save), interval, conditions and to stay as they are.
- `deliver_to` still falls back to a template's stored To when it's given no `to:` (an app's selections send that way); only the admin stops offering To.
- Tests run with `bin/de exec bin/rails test <file>` from `~/Developer/entdec/nuntius-develop`; JS tests with `bin/de exec npm test`.
- Commit messages in the repo's style (a sentence saying what it does); no attribution trailers.

## Review Focus

- An outbox event recorded while the option was on, dispatched after it's switched off: sends nothing (Task 2 test).
- A template edited and saved with the option off that had `event: "active"` and an interval: becomes `on_demand`, interval and recurrence cleared (Task 1 test).
- `Template#deliver_to` with conditions that aren't met, option off: still sends (Task 2 test).
- A campaign with conditions saved before, option off: sends to every subscribed subscriber (Task 2 test).
- Patching `template[event]` or `template[conditions]` through the admin with the option off: ignored, not saved (Task 3 test).

---

### Task 1: The option, and templates saved as on demand

**Files:**
- Modify: `lib/nuntius/configuration.rb` (next to `allow_custom_events`)
- Modify: `app/models/nuntius/template.rb` (`compose_event`, its `before_validation`)
- Create: `test/support/triggers_off.rb`
- Test: `test/models/nuntius/template_test.rb`

**Interfaces:**
- Produces: `Nuntius.config.triggers` (boolean); `TriggersOff`, a test module whose `setup` sets `Nuntius.config.triggers = false` and `teardown` sets it back to `true`.

- [ ] **Step 1: Write the failing tests** in `template_test.rb`, `include TriggersOff` in a nested class `TriggersOffTest` (so other tests keep the option on):

```ruby
test "a template saved is sent on demand, its timing cleared" do
  template = Nuntius::Template.create!(description: "Born", klass: "User", transport: "mail", event: "before_born_on", interval: "2 weeks", recurrence: "yearly", html: "Hi")
  assert_equal "on_demand", template.event
  assert_nil template.interval
  assert_nil template.recurrence
end

test "its conditions and to stay stored" do
  template = Nuntius::Template.create!(description: "W", klass: "User", transport: "mail", event: "active", to: "a@example.com", conditions: {"match" => "all", "rules" => [{"variable" => "user.state", "operator" => "is", "value" => "active"}]}, html: "Hi")
  assert_equal "a@example.com", template.to
  assert_equal 1, template.conditions["rules"].size
end
```

- [ ] **Step 2: Run, expect FAIL** (`undefined method 'triggers'`): `bin/de exec bin/rails test test/models/nuntius/template_test.rb`

- [ ] **Step 3: Implement.** Add the option with a comment saying what `false` does (the spec's Design). In `Template`, the `before_validation :compose_event` also runs when `!Nuntius.config.triggers`; `compose_event` then takes `based_on` as `"on_demand"`. Require `test/support/triggers_off.rb` the way `email_design_helper.rb` is.

- [ ] **Step 4: Run, expect PASS**, and the whole `test/models` folder unchanged.

- [ ] **Step 5: Commit**

### Task 2: Sending: no events, no time, no conditions

**Files:**
- Modify: `lib/nuntius.rb` (`fire`)
- Modify: `app/jobs/nuntius/timebased_events_job.rb` (`perform`)
- Modify: `app/messengers/nuntius/base_messenger.rb` (`dispatch`, `sends?`)
- Modify: `app/services/nuntius/deliver_campaign_service.rb` (the `conditions_met?` check)
- Test: `test/nuntius_test.rb`, `test/state_machine_test.rb`, `test/jobs/nuntius/time_based_events_job_test.rb`, `test/services/deliver_campaign_service_test.rb`, `test/models/nuntius/template_test.rb`

**Interfaces:**
- Consumes: `Nuntius.config.triggers`, `TriggersOff` (Task 1).

- [ ] **Step 1: Write the failing tests**, each in a nested class with `include TriggersOff`:
  - `nuntius_test.rb`: "fire sends nothing": a template on `User` `active` with a To; `Nuntius.fire(:active, user)` enqueues no `Nuntius::MessengerJob` (`assert_no_enqueued_jobs only: Nuntius::MessengerJob`).
  - `state_machine_test.rb`: "a transition sends nothing": as the first test there, `user.activate!` in a transaction, `assert_performed_jobs 0` and `Nuntius::Event.count == 0`. And "an event recorded before is dropped": create a `Nuntius::Event` for the user (`transition_to: "active"`, `transition_attribute: "state"`), call `user.dispatch_nuntius_events`; no job performed, the event deleted.
  - `time_based_events_job_test.rb`: "sends nothing": a due template as the file's existing passing test makes it, but with its event and interval written by `update_columns` after the option is off (else Task 1 makes it on demand); `perform_now` creates no `Nuntius::Message`.
  - `deliver_campaign_service_test.rb`: "conditions aren't checked": a campaign whose conditions exclude a subscriber (as the existing conditions test there); with the option off, that subscriber gets a message.
  - `template_test.rb`: "deliver_to sends whatever its conditions": a template whose conditions aren't met, `deliver_to(user)` with its stored To returns one message.

- [ ] **Step 2: Run each file, expect FAIL**

- [ ] **Step 3: Implement.** `Nuntius.fire` returns early when `!Nuntius.config.triggers` (`Nuntius.event` goes through it; `EventsTransaction#dispatch_nuntius_events` still deletes its events, then fires nothing; its `after_transition` already asks `templates?`, which then finds none: make `templates?` return false when the option is off, so no event is recorded). `TimebasedEventsJob#perform` returns at once. `dispatch` and `sends?` check conditions only when `Nuntius.config.triggers`. `DeliverCampaignService` skips its `conditions_met?` the same way.

- [ ] **Step 4: Run each file, expect PASS**; then the whole suite: `bin/de exec bin/rails test`, unchanged with the option on.

- [ ] **Step 5: Commit**

### Task 3: The admin

**Files:**
- Modify: `app/views/nuntius/admin/templates/_trigger.html.erb`, `app/views/nuntius/admin/templates/edit.html.erb`
- Modify: `app/views/nuntius/admin/campaigns/edit.html.erb`
- Modify: `app/controllers/nuntius/admin/templates_controller.rb` (`template_params`), `app/controllers/nuntius/admin/campaigns_controller.rb` (its params)
- Modify: `app/javascript/nuntius/blocks/email.js` (`recipient`'s To), and the `kits/messages.js` editor if it shows To
- Test: `test/integration/admin_triggers_off_test.rb` (new), `test/javascript/email_test.mjs`

**Interfaces:**
- Consumes: `Nuntius.config.triggers`, `TriggersOff`.
- Produces: the editor option `recipients: false`: the email editor's (and messages editor's) root has no To field when it's given.

- [ ] **Step 1: Write the failing tests** in `admin_triggers_off_test.rb` (`include TriggersOff`), on a template of `klass: "User"`, `transport: "mail"` with a layout (designed) and one without (Edit tab), and a draft campaign:
  - The template's edit page has the class pill (`select[name='template[klass]']`) and none of: `template[based_on]`, `template[event]`, `template[timestamp]`, `template[interval_amount]`, `template[recurrence]`, `template[timebased_limit]`, `template[conditions][match]`, `input[name='template[to]']`, `template[auto_description]`; `template[enabled]` is there.
  - The editor's options (`data-tess-edit-options-value`, as `admin_email_design_test.rb` reads them) include `"recipients":false`.
  - `patch` with `template: {event: "active", interval: "1 day", conditions: {match: "all", rules: {"0" => {variable: "user.email", operator: "is", value: "x"}}}, to: "x@example.com"}`: the template's event stays `on_demand`, conditions and to unchanged.
  - The campaign's edit page has `campaign[list_id]` and `campaign[publish_at]`, no `campaign[conditions][match]`; a patch with conditions leaves them unchanged.
  - `email_test.mjs`: with `{template: true, recipients: false}` the root's `data.to` field isn't visible; with `{template: true}` it is.

- [ ] **Step 2: Run, expect FAIL**: `bin/de exec bin/rails test test/integration/admin_triggers_off_test.rb`, `bin/de exec npm test`

- [ ] **Step 3: Implement.** In `_trigger.html.erb`, with the option off: "Send via [transport] for [class]" only (the `transport` hidden field, the class pill), no toggles, conditions or due count. In `edit.html.erb`: no auto-description toggle; the Edit tab without To; the email and message editors get `recipients: false` in their options and `attributes` without `:to`. In the campaign's edit: no `nuntius_conditions` (both places). In the controllers, leave out of the permitted params `event based_on timestamp direction interval interval_amount interval_unit recurrence timebased_limit to auto_description` and `conditions` (template), `conditions` (campaign). In `email.js` the To field's `visible` also asks `editor.options.recipients !== false`.

- [ ] **Step 4: Run, expect PASS**; then `test/integration` whole, and `npm test`, unchanged.

- [ ] **Step 5: Commit**

### Task 4: Docs

**Files:**
- Modify: `README.md` (configuration section, near `can_create_global`)
- Modify: `lib/generators/nuntius/templates/config/initializers/nuntius.rb`
- Modify: `CHANGELOG.md` (the unreleased section)

- [ ] **Step 1:** README: a paragraph on `config.triggers = false`, what it does (the spec's Design in a few lines), that what was stored stays, and that switching it off stops templates that go by an event or a time, so an app sends those another way first. Generator: the option commented out with a one-line explanation. Changelog: one entry.
- [ ] **Step 2: Commit**
