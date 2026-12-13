const assert = require("node:assert/strict")
const test = require("node:test")
const dock = require("../DockModel.js")

test("Dock preferences normalize edges and respect explicitly empty pins", () => {
  const defaults = { pinned: ["browser.desktop"] }
  assert.equal(dock.normalizePosition(" LEFT "), "left")
  assert.equal(dock.normalizePosition("unknown"), "bottom")
  assert.equal(dock.isVertical("right"), true)
  assert.equal(dock.isVertical("top"), false)
  assert.deepEqual(dock.pinnedIds({}, defaults), ["browser"])
  assert.deepEqual(dock.pinnedIds({ pinned: [] }, defaults), [])
  assert.deepEqual(dock.pinnedIds({ pinned: [" editor.desktop ", "editor", "", "terminal"] }, defaults), [
    "editor", "terminal"
  ])
})

test("Dock size, background, border, and luminance helpers validate bounds and normalize defaults", () => {
  assert.equal(dock.MAX_SIZE_LEVEL, 6)
  assert.equal(dock.DEFAULT_BACKGROUND_TRANSPARENCY, 10)
  assert.equal(dock.MAX_BORDER_WIDTH, 5)

  for (const level of [1, 3, 6]) assert.equal(dock.isSizeLevel(level), true)
  for (const invalid of [0, 7, -1, 2.5, "3", null, undefined]) {
    assert.equal(dock.isSizeLevel(invalid), false)
    assert.equal(dock.normalizeSizeLevel(invalid), 3)
  }
  assert.equal(dock.normalizeSizeLevel(5), 5)

  for (const percent of [0, 50, 100]) assert.equal(dock.isBackgroundTransparency(percent), true)
  for (const invalid of [-1, 101, 12.5, "50", NaN, null]) assert.equal(dock.isBackgroundTransparency(invalid), false)

  for (const width of [0, 2, 5]) assert.equal(dock.isBorderWidth(width), true)
  for (const invalid of [-1, 6, 1.5, "2", null]) assert.equal(dock.isBorderWidth(invalid), false)

  assert.equal(dock.normalizeBackgroundStyle("translucent"), "translucent")
  assert.equal(dock.normalizeBackgroundStyle("blur"), "blur")
  assert.equal(dock.normalizeBackgroundStyle("system"), "system")
  assert.equal(dock.normalizeBackgroundStyle("other"), "system")

  assert.equal(dock.isLightBackground({ r: 1, g: 1, b: 1 }), true)
  assert.equal(dock.isLightBackground({ r: 0, g: 0, b: 0 }), false)
})

test("Terminal windows can map to explicit app IDs and Omarchy TUI launchers", () => {
  const entries = [
    { id: "editor", command: ["/usr/bin/nvim"], runInTerminal: true },
    { id: "web", execString: "terminal --app-id=example.web" },
    { id: "helper", command: ["helper"], runInTerminal: false }
  ]
  assert.equal(dock.claimingEntryId("example.web", entries), "web")
  assert.equal(dock.claimingEntryId("org.omarchy.nvim", entries), "editor")
  assert.equal(dock.claimingEntryId("example", entries), "")
  assert.equal(dock.claimingEntryId("org.omarchy.helper", entries), "")
})

test("Dock groups windows by app and keeps minimized windows available to restore", () => {
  const editor = { key: "editor", hasEntry: true, workspaceId: 1 }
  const editorOther = { key: "editor", hasEntry: true, workspaceId: 2 }
  const minimized = { key: "minimized-app", minimized: true, workspaceId: -2 }
  const windows = [
    editor,
    { key: "background-helper", hasEntry: false, workspaceId: 1 },
    { key: "scratchpad", hasEntry: true, workspaceId: -1 },
    editorOther,
    minimized
  ]
  assert.deepEqual(dock.buildItems(["browser", "editor"], windows), [
    { key: "browser", pinned: true, windows: [] },
    { key: "editor", pinned: true, windows: [editor, editorOther] },
    { key: "minimized-app", pinned: false, windows: [minimized] }
  ])
  assert.equal(dock.isMinimizedWorkspace("special:minimized"), true)
  assert.equal(dock.isMinimizedWorkspace("special:scratchpad"), false)
})

test("Dock reordering keeps active slots stable and retains hidden pins on save", () => {
  const items = dock.buildItems(["browser", "editor"], [{ key: "terminal", hasEntry: true, workspaceId: 1 }])
  const order = dock.orderWithKeyAt(["browser", "editor"], "editor", 0)
  assert.deepEqual(dock.orderItems(items, [...order, "gone", "browser"]).map(item => item.key), [
    "editor", "browser", "terminal"
  ])
  assert.deepEqual(dock.pinsInOrder(["editor", "terminal", "browser"], { editor: true, browser: true }, [
    "browser", "uninstalled", "editor"
  ]), ["editor", "browser", "uninstalled"])
  assert.equal(dock.dropIndex(1, 23, 50, 3), 1)
  assert.equal(dock.dropIndex(1, 27, 50, 3), 2)
  assert.equal(dock.dropIndex(1, -500, 50, 3), 0)
})

test("App IDs matching object properties still group and reorder", () => {
  const minimized = { key: "constructor", hasEntry: false, minimized: true, workspaceId: -2 }
  const items = dock.buildItems(["__proto__"], [minimized])
  assert.deepEqual(items, [
    { key: "__proto__", pinned: true, windows: [] },
    { key: "constructor", pinned: false, windows: [minimized] }
  ])

  const order = ["toString", "constructor", "constructor"]
  assert.deepEqual(dock.orderItems(items, order), [items[1], items[0]])
})

test("Window activation falls back to the focused window and workspace when history is unavailable", () => {
  const windows = [
    { workspaceId: 2 },
    { workspaceId: -2, minimized: true },
    { workspaceId: 1 },
    { workspaceId: 1 }
  ]
  assert.equal(dock.pickWindow([], 1), -1)
  assert.equal(dock.pickWindow(windows, 1), 2)
  assert.equal(dock.pickWindow(windows, 3), 1)

  assert.equal(dock.pickWindow(windows.map((window, index) => ({ ...window, activated: index === 3 })), 1), 3)
})

test("Window activation uses compositor focus history across apps and workspaces", () => {
  const b1 = { address: "0xb1", workspaceId: 1 }
  const b2 = { address: "b2", workspaceId: 1 }
  const clients = [
    { address: "0xb1", focusHistoryID: 2 },
    { address: "0xb2", focusHistoryID: 1 },
    { address: "0xa", focusHistoryID: 0 }
  ]
  assert.equal(dock.pickWindow([b1, b2], 1, clients), 1)
  assert.equal(dock.pickWindow([b1, { ...b2, workspaceId: 2 }], 1, clients), 1)
  assert.equal(dock.pickWindow([b1, { ...b2, workspaceId: -2, minimized: true }], 1, clients), 1)

  clients[1].focusHistoryID = 0
  clients[2].focusHistoryID = 1
  assert.equal(dock.pickWindow([b1, { ...b2, activated: true }], 1, clients), 1)
  assert.equal(dock.pickWindow([b1], 1, clients), 0)

  clients[0].focusHistoryID = -1
  assert.equal(dock.pickWindow([b1, { ...b2, workspaceId: 2 }], 1, clients), 1)
  clients[1].focusHistoryID = -1
  assert.equal(dock.pickWindow([b1, b2], 1, clients), 0)
})

test("Windows without an app ID can map to desktop entries by title", () => {
  const entries = [
    { id: "bytedance-feishu", name: "Feishu", genericName: "Feishu", icon: "bytedance-feishu" },
    { id: "hidden.app", name: "Feishu Hidden", noDisplay: true },
    { id: "org.gnome.Nautilus", name: "Files", genericName: "File Manager", startupClass: "Nautilus" },
    { id: "localized", name: "飞书", genericName: "飞书", id: "bytedance-feishu" }
  ]

  assert.equal(dock.entryForTitle("Feishu", entries)?.id, "bytedance-feishu")
  assert.equal(dock.entryForTitle("feishu", entries)?.id, "bytedance-feishu")
  assert.equal(dock.entryForTitle("Files", entries)?.id, "org.gnome.Nautilus")
  assert.equal(dock.entryForTitle("Nautilus", entries)?.id, "org.gnome.Nautilus")
  assert.equal(dock.entryForTitle("File Manager", entries)?.id, "org.gnome.Nautilus")
  assert.equal(dock.entryForTitle("bytedance-feishu.desktop", entries)?.id, "bytedance-feishu")
  assert.equal(dock.entryForTitle("Feishu Hidden", entries), null)
  assert.equal(dock.entryForTitle("", entries), null)
  assert.equal(dock.entryForTitle("   ", entries), null)
  assert.equal(dock.entryForTitle("Unknown Application", entries), null)

  const localizedEntries = [
    { id: "bytedance-feishu", name: "飞书", genericName: "飞书" }
  ]
  assert.equal(dock.entryForTitle("Feishu", localizedEntries)?.id, "bytedance-feishu")
})
