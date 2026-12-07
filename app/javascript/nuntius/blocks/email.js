// A template's or campaign's own settings in the email's root Inspect,
// besides its subject and preview text: when it sends (a template's trigger
// sentence and conditions with its Enabled, see
// app/views/nuntius/admin/templates/_trigger.html.slim, or a campaign's
// publish at), a campaign's list and conditions, whom it sends to, its
// tracking and its layout. From, To and the tracking are part of the document
// (Concerns::EmailDesigned#assign_design), the slots are the form's own
// fields, always open. A template the app sends has its Sending instead of When and Recipient. Only in a template's or campaign's editor, which says
// so in its options; a layout's has its name and description instead.

import { extendBlock } from "tess_edit/core/registry"
import "nuntius/email/kit"

const template = (node, editor) => Boolean(editor.options.template)
const sends = (node, editor) => Boolean(editor.options.template || editor.options.campaign)
// A template the app sends by itself (config.triggers false in the app, the editor's triggers: false): no When, as
// the app decides, nor To, as it's the sender's. What it sends, for which class, and its From are its Sending
const sentByApp = (node, editor) => template(node, editor) && editor.options.triggers === false
const fromFields = (visible) => [
  // When the app decides whom it's from (config.from_domain, config.fixed_from) the form's own field, a slot
  { key: "data.from", label: "From", type: "text", liquid: "output", visible: (node, editor) => visible(node, editor) && !editor.options.fromSlot, hint: "The provider's sender when empty." },
  { key: "from", label: "From", type: "slot", slot: "from", visible: (node, editor) => visible(node, editor) && Boolean(editor.options.fromSlot) }
]

// Also the editors of the other transports' messages (kits/messages.js)
export const when = (before) => ({
  title: "When",
  before,
  fields: [{ key: "trigger", label: "", type: "slot", slot: "trigger", visible: (node, editor) => !sentByApp(node, editor) }]
})

// A template the app sends: what it sends and for which class (the trigger slot, with its key and Enabled), its From
export const sending = (before) => ({
  title: "Sending",
  before,
  fields: [{ key: "trigger", label: "", type: "slot", slot: "trigger", visible: sentByApp }, ...fromFields(sentByApp)]
})

// A campaign's list and conditions
export const audience = (before) => ({
  title: "Audience",
  before,
  fields: [{ key: "audience", label: "", type: "slot", slot: "audience" }]
})

export const recipient = (before) => ({
  title: "Recipient",
  before,
  fields: [
    ...fromFields((node, editor) => sends(node, editor) && !sentByApp(node, editor)),
    // Not when whom it goes to is the sender's (config.triggers false in the app)
    { key: "data.to", label: "To", type: "text", liquid: "output", visible: (node, editor) => template(node, editor) && editor.options.recipients !== false }
  ]
})

extendBlock("email", {
  fields: [
    when("Message"),
    sending("Message"),
    audience("Message"),
    recipient("Message"),
    {
      title: "Tracking",
      before: "Layout",
      fields: [
        { key: "data.linkTracking", label: "Links", type: "toggle", on: true, off: false, visible: sends },
        { key: "data.openTracking", label: "Opens", type: "toggle", on: true, off: false, visible: sends }
      ]
    },
    // A layout's own name (also its card's title) and description
    {
      title: "Details",
      before: "Message",
      fields: [
        { key: "name", label: "Name", type: "slot", slot: "name" },
        { key: "description", label: "Description", type: "slot", slot: "description" }
      ]
    },
    {
      title: "Layout",
      fields: [{ key: "layout", label: "Template's layout", type: "slot", slot: "layout" }]
    }
  ]
})
