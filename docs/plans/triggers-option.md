# Templates and campaigns without a when: `config.triggers`

Design of 2026-12-04.

## Why

An app that decides itself when to send (by automations of its own) uses
Nuntius only for what to send: templates and campaigns are content, as a
document template is, sent when something asks for it (`Template#deliver_to`,
a campaign scheduled by a person). A template's event, timing, conditions and
recipients would be a second place deciding when and to whom, which nothing
in such an app acts on, or which acts besides it and sends twice. Other apps
keep events, timing and conditions as they are.

## Approaches

- **One option, `config.triggers`** (picked): switches off the when
  everywhere, in the admin and in sending.
- Two options, for templates and campaigns apart: more to explain, and
  nobody needs one without the other; it can be split later.
- Only hiding fields in the admin (rejected): templates that have an event
  keep sending, and conditions saved before still filter.

## Design

`option :triggers, default: true`. With `false`:

- **Admin**
  - A template's trigger slot is only "Send via [mail] for [Contact]": no
    based-on pill (also not "on demand": every template is), event,
    timestamp, interval, recurrence, conditions, due count or send limit.
    No To, in the email editor's root nor on the Edit tab: whom it goes to
    is the sender's (`deliver_to(to:)`). Enabled and Global stay.
  - The Edit tab (a template without a layout, or on an old one) the same.
  - A campaign has no conditions (its audience slot and the Edit tab); its
    list and publish time stay.
  - The description isn't made from a trigger sentence that's no longer
    there: it's typed.
- **Model**: a template saved gets the event `on_demand` (`compose_event`,
  `based_on` taken as on demand), so nothing needs migrating. Its conditions
  and to stay stored and unused, and apply again when the option is back on;
  its event and timing stay only until it's saved.
- **Sending**
  - `Nuntius.fire` and `Nuntius.event`, and the transaction outbox
    (`EventsTransaction`), send nothing.
  - `TimebasedEventsJob` sends nothing.
  - `DeliverCampaignService` doesn't check a campaign's conditions.
  - `Template#deliver_to` doesn't check a template's conditions.
  - `deliver_to` and `CampaignPublishJob` otherwise as now.
- **Tests**: those there are unchanged (the option on), and tests with it
  off for the admin, the model and each way of sending.
- **Docs**: the README and the generator's initializer explain the option.

## Not in this change

- An app switching it off: its templates that go by an event or a time
  have to be sent another way first, or they stop. That includes messages
  the app's own features need (a sign-in code), which it sends by
  `deliver_to` itself.

## Left to the builder

- Whether `deliver_to` without `to:` still falls back to a template's stored
  To when the option is off (hidden, but maybe set before).
