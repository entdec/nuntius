// A template's own settings in the email's root Inspect (nuntius/blocks/email.js).
import { test } from "node:test"
import assert from "node:assert/strict"
import { getBlock } from "tess_edit/core/registry"
import "nuntius/blocks/email"

test("the root has a template's trigger, recipient and tracking, and a layout's details, around TessEdit's groups", () => {
  const groups = getBlock("email").fields
  assert.deepEqual(groups.map((group) => group.title), ["When", "Sending", "Audience", "Recipient", "Details", "Message", "Tracking", "Layout", "Theme", "Custom CSS"])
  assert.deepEqual(groups.find((group) => group.title === "Details").fields.map((field) => field.slot), ["name", "description"])
  assert.deepEqual(groups.find((group) => group.title === "When").fields.map((field) => [field.type, field.slot]), [["slot", "trigger"]])
  assert.equal(groups.find((group) => group.title === "Layout").fields.at(-1).slot, "layout")
})

test("From, To and the tracking show in a template's editor, all but To in a campaign's", () => {
  const fields = getBlock("email").fields.flatMap((group) => group.fields).filter((field) => ["data.from", "data.to", "data.linkTracking", "data.openTracking"].includes(field.key))
  const shown = (options) => fields.filter((field) => field.visible(null, { options })).map((field) => field.key)
  assert.deepEqual(shown({ template: true }), ["data.from", "data.to", "data.linkTracking", "data.openTracking"])
  assert.deepEqual(shown({ campaign: true }), ["data.from", "data.linkTracking", "data.openTracking"])
  assert.deepEqual(shown({}), [])
})

test("a template the app sends has its Sending (what, for which class, From) instead of When and Recipient", () => {
  const groups = getBlock("email").fields
  const shown = (title, options) => groups.find((group) => group.title === title).fields.filter((field) => field.visible(null, { options })).map((field) => field.key)
  const byApp = { template: true, triggers: false, recipients: false }
  assert.deepEqual([shown("When", byApp), shown("Sending", byApp), shown("Recipient", byApp)], [[], ["trigger", "data.from"], []])
  assert.deepEqual(shown("Sending", { ...byApp, fromSlot: true }), ["trigger", "from"])
  assert.deepEqual([shown("When", { template: true }), shown("Sending", { template: true }), shown("Recipient", { template: true })], [["trigger"], [], ["data.from", "data.to"]])
  assert.deepEqual([shown("When", { campaign: true }), shown("Sending", { campaign: true }), shown("Recipient", { campaign: true })], [["trigger"], [], ["data.from"]])
})

test("To doesn't show when the template's editor says it has no recipients", () => {
  const to = getBlock("email").fields.flatMap((group) => group.fields).find((field) => field.key === "data.to")
  assert.equal(to.visible(null, { options: { template: true, recipients: false } }), false)
  assert.equal(to.visible(null, { options: { template: true } }), true)
})
