const assert = require("node:assert/strict")
const test = require("node:test")
const model = require("../ExtensionSettingsModel.js")

test("Extension settings field schemas validate all supported types and defaults", () => {
  const fields = model.readFields([
    { key: "title", label: "Title", type: "string", default: "Hello" },
    { key: "show", label: "Show", type: "boolean", default: true },
    { key: "limit", label: "Limit", type: "number", default: 5 },
    {
      key: "palette",
      label: "Palette",
      type: "choice",
      default: "warm",
      options: [{ value: "warm", label: "Warm" }, { value: "cool", label: "Cool" }]
    },
    { key: "folders", label: "Folders", type: "directory", multiple: true, default: ["/tmp/a", "/tmp/b"] },
    { key: "singleDir", label: "Single", type: "directory", default: "" }
  ])

  assert.deepEqual(fields[4].default, ["/tmp/a", "/tmp/b"])
  assert.equal(fields[0].multiple, false)
  assert.equal(fields[4].multiple, true)

  assert.throws(() => model.readFields([{ key: "bad", label: "Bad", type: "number", default: "NaN" }]))
  assert.throws(() => model.readFields([{ key: "dup", label: "A", type: "boolean", default: true }, { key: "dup", label: "B", type: "boolean", default: false }]))
})

test("Extension settings check and resolve preserve valid items and flag invalid ones", () => {
  const fields = model.readFields([
    { key: "names", label: "Names", type: "string", multiple: true, default: ["Default"] },
    { key: "count", label: "Count", type: "number", default: 10 },
    { key: "dirs", label: "Dirs", type: "directory", multiple: true, default: [] }
  ])

  const resolved = model.resolve(fields, {
    names: ["One", 2, "Two"],
    count: "bad",
    dirs: ["/var/log/", "/var/log", "relative/path", "/"]
  })

  assert.deepEqual(resolved.values.names, ["One", "Two"])
  assert.equal(resolved.values.count, 10)
  assert.deepEqual(resolved.values.dirs, ["/var/log", "/"])
  assert.deepEqual({ ...resolved.invalid }, { names: true, count: true, dirs: true })

  const malformed = model.resolve(fields, ["not-an-object"])
  assert.deepEqual({ ...malformed.invalid }, { names: true, count: true, dirs: true })
  assert.equal(malformed.values.count, 10)
})

test("Extension entry normalization deduplicates by enabled priority and warns on invalid shapes", () => {
  const warnings = []
  const entries = model.readEntries([
    "trash",
    { path: "/ext/one/", enabled: false, settings: { flag: false } },
    { path: "/ext/one", enabled: true, settings: { flag: true } },
    { id: "trash", enabled: false },
    { id: "bad", path: "/both" },
    123
  ], (ref, message) => warnings.push([ref, message]))

  assert.deepEqual(entries, [
    { reference: "trash", enabled: true, settings: undefined },
    { reference: "/ext/one", enabled: true, settings: { flag: true } }
  ])
  assert.equal(warnings.length, 2)
  assert.deepEqual(model.readEntries("not-array", (ref, msg) => warnings.push([ref, msg])), [])
  assert.equal(warnings.length, 3)
})

test("Extension entry mutations preserve untouched entries, unknown fields, and upgrade string references", () => {
  const defaults = [{ id: "trash", enabled: true }]
  const initial = [
    "trash",
    { path: "/ext/multi/", enabled: false, future: "keep", settings: { a: 1, keep: true } },
    "/ext/other"
  ]

  const disabled = model.mutateExtensions(initial, defaults, { reference: "trash", action: "setEnabled", enabled: false })
  assert.deepEqual(disabled[0], { id: "trash", enabled: false })
  assert.equal(disabled[2], "/ext/other")

  const updated = model.mutateExtensions(disabled, defaults, { reference: "/ext/multi", action: "setSetting", key: "a", value: 2 })
  assert.deepEqual(updated[1], { path: "/ext/multi/", enabled: false, future: "keep", settings: { a: 2, keep: true } })

  const added = model.mutateExtensions(undefined, defaults, { reference: "/ext/new/", action: "addExternal", enabled: true, allowCreate: true })
  assert.deepEqual(added, [{ id: "trash", enabled: true }, { path: "/ext/new", enabled: true }])

  const removed = model.mutateExtensions(updated, defaults, { reference: "/ext/multi", action: "remove" })
  assert.equal(removed.length, 2)

  assert.throws(() => model.mutateExtensions([], defaults, { reference: "missing", action: "setSetting", key: "k", value: 1 }))
  assert.throws(() => model.mutateExtensions({}, defaults, { reference: "trash", action: "setEnabled", enabled: false }))
})
