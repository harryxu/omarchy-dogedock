// The dock's state that does not need Quickshell: where it sits, which apps it
// shows, and which window a click brings forward.

var POSITIONS = ["top", "bottom", "left", "right"]
var MAX_SIZE_LEVEL = 6
var DEFAULT_BACKGROUND_TRANSPARENCY = 10
var MAX_BORDER_WIDTH = 5

function normalizePosition(value) {
  var position = String(value || "").trim().toLowerCase()
  return POSITIONS.indexOf(position) >= 0 ? position : "bottom"
}

function isVertical(position) {
  var normalized = normalizePosition(position)
  return normalized === "left" || normalized === "right"
}

function isSizeLevel(value) {
  return Number.isInteger(value) && value >= 1 && value <= MAX_SIZE_LEVEL
}

function normalizeSizeLevel(value) {
  return isSizeLevel(value) ? value : 3
}

function isBackgroundTransparency(value) {
  return Number.isInteger(value) && value >= 0 && value <= 100
}

function isBorderWidth(value) {
  return Number.isInteger(value) && value >= 0 && value <= MAX_BORDER_WIDTH
}

function normalizeBackgroundStyle(value) {
  return value === "translucent" || value === "blur" ? value : "system"
}

function isLightBackground(color) {
  return 0.2126 * color.r + 0.7152 * color.g + 0.0722 * color.b >= 0.5
}

function normalizeId(value) {
  var id = String(value || "").trim()
  if (id.slice(-8) === ".desktop") id = id.slice(0, -8)
  return id
}

function pinnedIds(dockConfig, defaultsConfig) {
  var source = dockConfig && Array.isArray(dockConfig.pinned) ? dockConfig.pinned
    : (defaultsConfig && Array.isArray(defaultsConfig.pinned) ? defaultsConfig.pinned : [])
  var ids = []
  for (var i = 0; i < source.length; i++) {
    var id = normalizeId(source[i])
    if (id && ids.indexOf(id) === -1) ids.push(id)
  }
  return ids
}

// App windows on regular workspaces need a visible desktop entry or an
// AppImage bundle. A minimized window always belongs, since the dock is the
// only way back to it.
function isDockWindow(window, appImages) {
  if (!window || !window.key) return false
  if (window.minimized === true) return true
  return window.workspaceId >= 1 && (window.hasEntry === true
    || !!(window.appImageCandidate && appImages && appImages[window.pid]))
}

// Minimizing moves a window to this special workspace, and the dock brings it
// back.
var MINIMIZED_WORKSPACE = "special:minimized"

function isMinimizedWorkspace(name) {
  return String(name || "") === MINIMIZED_WORKSPACE
}

// A terminal app's window carries the app id its launcher gave the terminal,
// which no desktop entry names as its class. The entry that passes that app id
// claims it, and so does a terminal entry for the command Omarchy's TUI
// launcher named it after (org.omarchy.nvim for nvim). Entries are
// { id, execString, command, runInTerminal }.
function claimingEntryId(appId, entries) {
  var id = String(appId || "")
  if (!id) return ""
  var list = entries || []
  var flag = "--app-id=" + id
  for (var i = 0; i < list.length; i++) {
    var words = String(list[i].execString || "").split(/\s+/)
    if (words.indexOf(flag) >= 0) return list[i].id
  }
  if (id.indexOf("org.omarchy.") !== 0) return ""
  var command = id.slice("org.omarchy.".length)
  for (var j = 0; j < list.length; j++) {
    var program = String((list[j].command || [])[0] || "")
    if (list[j].runInTerminal && program.slice(program.lastIndexOf("/") + 1) === command) return list[j].id
  }
  return ""
}

// Windows from native Wayland clients with empty or missing app IDs (such as
// Feishu) can identify their application from window titles and desktop entries.
function entryForTitle(rawTitle, entries) {
  var title = String(rawTitle || "").trim()
  if (!title) return null
  var lower = normalizeId(title).toLowerCase()
  var list = entries || []
  for (var i = 0; i < list.length; i++) {
    var entry = list[i]
    if (!entry || entry.noDisplay) continue
    if (normalizeId(entry.id).toLowerCase() === lower) return entry
  }
  for (var j = 0; j < list.length; j++) {
    var byClass = list[j]
    if (!byClass || byClass.noDisplay) continue
    if (String(byClass.startupClass || "").trim().toLowerCase() === lower) return byClass
  }
  for (var k = 0; k < list.length; k++) {
    var byName = list[k]
    if (!byName || byName.noDisplay) continue
    if (String(byName.name || "").trim().toLowerCase() === lower) return byName
  }
  for (var m = 0; m < list.length; m++) {
    var byGeneric = list[m]
    if (!byGeneric || byGeneric.noDisplay) continue
    if (String(byGeneric.genericName || "").trim().toLowerCase() === lower) return byGeneric
  }
  if (/^[a-z0-9]{3,}$/.test(lower)) {
    for (var n = 0; n < list.length; n++) {
      var candidate = list[n]
      if (!candidate || candidate.noDisplay) continue
      var id = normalizeId(candidate.id).toLowerCase()
      if (id.endsWith("-" + lower) || id.endsWith("." + lower)) return candidate
    }
  }
  return null
}

// Entries that can claim a terminal app's window: those run in a terminal,
// and those that hand the terminal an app id of their own.
function terminalEntries(entries) {
  var values = entries || []
  var out = []
  for (var i = 0; i < values.length; i++) {
    var entry = values[i]
    if (entry.runInTerminal || String(entry.execString || "").indexOf("--app-id=") >= 0)
      out.push({ id: entry.id, execString: entry.execString, command: entry.command, runInTerminal: entry.runInTerminal })
  }
  return out
}

function findEntryById(id, entries, byId) {
  if (typeof byId === "function") {
    var resolved = byId(id)
    if (resolved) return resolved
  }
  var list = entries || []
  for (var i = 0; i < list.length; i++) {
    if (list[i] && list[i].id === id) return list[i]
  }
  return null
}

function entryForAppId(appId, entries, heuristicLookup, byId, terminals) {
  var entry = typeof heuristicLookup === "function" ? heuristicLookup(appId) : null
  if (entry && !entry.noDisplay) return entry
  // A hidden entry can win the lookup by id, as an app that writes its own
  // desktop file does. A visible entry naming the app id as its startup
  // class still claims the window.
  var name = String(appId || "").toLowerCase()
  var values = entries || []
  for (var i = 0; i < values.length; i++) {
    var candidate = values[i]
    if (!candidate.noDisplay && String(candidate.startupClass || "").toLowerCase() === name) return candidate
  }
  if (entry) return entry
  var id = claimingEntryId(appId, terminals || terminalEntries(values))
  if (id) return findEntryById(id, values, byId)
  var byTitle = entryForTitle(appId, values)
  return byTitle ? (byTitle.id ? (findEntryById(byTitle.id, values, byId) || byTitle) : byTitle) : null
}

function resolveWindow(windowInfo, entries, options) {
  if (!windowInfo) return null
  var opts = options || {}
  var ids = windowInfo.ids || []
  for (var i = 0; i < ids.length; i++) {
    var id = String(ids[i] || "").trim()
    if (!id) continue
    var entry = entryForAppId(id, entries, opts.heuristicLookup, opts.byId, opts.terminalEntries)
    if (entry) return {
      entry: entry,
      forceQuitEligible: normalizeId(id) === normalizeId(entry.id) || id === entry.startupClass
    }
  }
  var titles = windowInfo.titles || []
  for (var j = 0; j < titles.length; j++) {
    var title = String(titles[j] || "").trim()
    if (!title) continue
    var titleEntry = entryForTitle(title, entries)
    if (titleEntry) return {
      entry: titleEntry.id && typeof opts.byId === "function" ? (opts.byId(titleEntry.id) || titleEntry) : titleEntry,
      forceQuitEligible: false
    }
  }
  return null
}

// Pinned apps come first, in pin order, whether or not they run. Running apps
// that are not pinned follow in the order their first window appeared. Each
// window's key is its desktop entry ID or a fallback from the window itself.
function buildItems(pinned, windows, appImages) {
  var items = []
  var byKey = Object.create(null)

  function itemFor(key, isPinned) {
    if (!byKey[key]) {
      byKey[key] = { key: key, pinned: isPinned, windows: [] }
      items.push(byKey[key])
    }
    return byKey[key]
  }

  for (var i = 0; i < (pinned || []).length; i++) {
    if (pinned[i]) itemFor(pinned[i], true)
  }

  for (var j = 0; j < (windows || []).length; j++) {
    var window = windows[j]
    if (isDockWindow(window, appImages)) itemFor(window.key, false).windows.push(window)
  }

  return items
}

// Puts the items in the dock's own order, which the dock keeps for the
// session: an app keeps its slot while it stays in the dock, and an app that
// joins goes at the end. Items the order does not know yet follow in the order
// buildItems gave them.
function orderItems(items, order) {
  var byKey = Object.create(null)
  for (var i = 0; i < (items || []).length; i++) byKey[items[i].key] = items[i]
  var result = []
  var placed = Object.create(null)
  for (var j = 0; j < (order || []).length; j++) {
    var key = order[j]
    if (byKey[key] && !placed[key]) {
      result.push(byKey[key])
      placed[key] = true
    }
  }
  for (var k = 0; k < (items || []).length; k++) {
    if (!placed[items[k].key]) result.push(items[k])
  }
  return result
}

// The order with key moved to index, counted once key has left its old slot.
function orderWithKeyAt(order, key, index) {
  var keys = (order || []).filter(function(other) { return other !== key })
  keys.splice(Math.max(0, Math.min(keys.length, index)), 0, key)
  return keys
}

// Where a dragged icon lands: its own slot moved by however many slots the
// pointer has travelled, kept within the dock.
function dropIndex(fromIndex, offset, slotSize, count) {
  if (count <= 0 || !(slotSize > 0)) return fromIndex
  var target = fromIndex + Math.round(offset / slotSize)
  return Math.max(0, Math.min(count - 1, target))
}

// The pins to save for the dock's order: the pinned apps in that order, then
// pins the dock is not showing, because their app is not installed, as they
// were. pinned holds the pinned desktop ids as keys.
function pinsInOrder(order, pinned, allPinned) {
  var result = (order || []).filter(function(key) { return pinned[key] === true })
  for (var i = 0; i < (allPinned || []).length; i++) {
    if (result.indexOf(allPinned[i]) === -1 && (order || []).indexOf(allPinned[i]) === -1) result.push(allPinned[i])
  }
  return result
}

// Hyprland reports the most recent window as 0 and windows outside the
// history as -1. Keep workspace order as a fallback when history is missing.
function pickWindow(windows, workspaceId, clients) {
  var list = windows || []
  if (list.length === 0) return -1

  var history = Object.create(null)
  if (Array.isArray(clients)) {
    for (var i = 0; i < clients.length; i++) {
      var client = clients[i]
      if (client.address && Number.isInteger(client.focusHistoryID) && client.focusHistoryID >= 0)
        history[client.address.replace(/^0x/i, "")] = client.focusHistoryID
    }
  }

  var selected = 0
  var bestHistory = Infinity
  var bestFallback = Infinity
  for (var j = 0; j < list.length; j++) {
    var window = list[j]
    var focus = history[String(window.address || "").replace(/^0x/i, "")] ?? Infinity
    var fallback = window.activated ? 0 : window.minimized ? 2 : window.workspaceId === workspaceId ? 1 : 3
    if (focus < bestHistory || (focus === bestHistory && fallback < bestFallback)) {
      selected = j
      bestHistory = focus
      bestFallback = fallback
    }
  }
  return selected
}


if (typeof module !== "undefined") {
  module.exports = {
    POSITIONS: POSITIONS,
    MAX_SIZE_LEVEL: MAX_SIZE_LEVEL,
    DEFAULT_BACKGROUND_TRANSPARENCY: DEFAULT_BACKGROUND_TRANSPARENCY,
    MAX_BORDER_WIDTH: MAX_BORDER_WIDTH,
    normalizePosition: normalizePosition,
    isVertical: isVertical,
    isSizeLevel: isSizeLevel,
    normalizeSizeLevel: normalizeSizeLevel,
    isBackgroundTransparency: isBackgroundTransparency,
    isBorderWidth: isBorderWidth,
    normalizeBackgroundStyle: normalizeBackgroundStyle,
    isLightBackground: isLightBackground,
    normalizeId: normalizeId,
    pinnedIds: pinnedIds,
    isDockWindow: isDockWindow,
    isMinimizedWorkspace: isMinimizedWorkspace,
    claimingEntryId: claimingEntryId,
    entryForTitle: entryForTitle,
    terminalEntries: terminalEntries,
    entryForAppId: entryForAppId,
    resolveWindow: resolveWindow,
    buildItems: buildItems,
    orderItems: orderItems,
    orderWithKeyAt: orderWithKeyAt,
    dropIndex: dropIndex,
    pinsInOrder: pinsInOrder,
    pickWindow: pickWindow
  }
}
