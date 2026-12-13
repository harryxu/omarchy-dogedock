import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.Commons
import "DockBlur.js" as DockBlur
import "DockModel.js" as DockModel
import "ExtensionSettingsModel.js" as ExtensionSettingsModel
import "PanelBlur.js" as PanelBlur
import "settings"

// An app dock for every workspace layout, with pinned apps, running apps,
// and an application grid.
Item {
  id: root

  property var shell: null
  property var manifest: null
  property var compositor: Hyprland

  readonly property var appLibrary: shell ? shell.appLibrary : null
  property alias forceQuit: forceQuit
  property alias appImages: appImages
  property alias extensions: extensions
  property alias settingsPanel: settingsPanel
  property alias preferences: preferences
  property bool systemBlurEnabled: false
  readonly property bool savingExtension: preferences.savingExtension || extensions.importing
  readonly property string extensionSaveError: extensions.importError || preferences.extensionSaveError

  DockSettings {
    id: preferences
  }

  function setExtensionEnabled(reference, enabled) {
    var source = extensions.sourceFor(reference)
    if (source) preferences.setExtensionEnabled(source.reference, enabled)
  }

  function addExternalExtension(directory) {
    if (!savingExtension) extensions.importDirectory(directory)
  }

  function removeExternalExtension(reference) {
    var source = extensions.sourceFor(reference)
    if (!savingExtension && source && source.external) {
      extensions.importError = ""
      preferences.removeExternalExtension(reference)
    }
  }

  function setExtensionSetting(reference, key, value) {
    var source = extensions.sourceFor(reference)
    if (!source || !source.configuredEnabled) return
    var field = source.fields.find(function(field) { return field.key === key })
    if (!field) return
    var checked = ExtensionSettingsModel.check(field, value, field.default)
    if (!checked.invalid) preferences.setExtensionSetting(source.reference, key, checked.value)
  }

  DockExtensions {
    id: extensions

    configured: preferences.configuredExtensions
    onImportValidated: function(reference) { preferences.addExternalExtension(reference) }
  }

  // The dock's order for the session, as desktop ids, set when the user moves
  // an app: a drag moves it, and keeping it in the dock puts it at the end. An
  // app the order does not know yet goes at the end. Pins are saved in this
  // order.
  property var order: []

  // Entries that can claim a terminal app's window: those run in a terminal,
  // and those that hand the terminal an app id of their own.
  readonly property var terminalEntries: DockModel.terminalEntries(DesktopEntries.applications.values)

  readonly property var trackedWindows: {
    var windows = []
    var entries = DesktopEntries.applications.values
    var terminals = root.terminalEntries
    var toplevels = root.compositor && root.compositor.toplevels ? root.compositor.toplevels.values : []
    var options = {
      heuristicLookup: function(id) { return DesktopEntries.heuristicLookup(id) },
      byId: function(id) { return DesktopEntries.byId(id) },
      terminalEntries: terminals
    }
    for (var i = 0; i < toplevels.length; i++) {
      var toplevel = toplevels[i].wayland
      if (!toplevel || toplevel.parent) continue
      var ipc = toplevels[i].lastIpcObject || {}
      var match = DockModel.resolveWindow({
        ids: [toplevel.appId, ipc["class"], ipc.initialClass, ipc.appId],
        titles: [ipc.initialTitle, toplevel.title, ipc.title, toplevels[i].title]
      }, entries, options)
      var entry = match ? match.entry : null
      var fallbackId = toplevel.appId || ipc["class"] || ipc.initialClass || ipc.initialTitle || toplevel.title || ""
      var workspace = toplevels[i].workspace
      windows.push({
        key: entry ? DockModel.normalizeId(entry.id) : fallbackId,
        hasEntry: !!entry && !entry.noDisplay,
        appImageCandidate: !entry && !!fallbackId,
        forceQuitEligible: !!match && match.forceQuitEligible,
        workspaceId: workspace ? workspace.id : -1,
        minimized: !!workspace && DockModel.isMinimizedWorkspace(workspace.name),
        address: toplevels[i].address,
        pid: Number(ipc.pid || 0),
        toplevel: toplevel
      })
    }

    return windows
  }

  // A pinned app that is not installed has nothing to launch, so it is left
  // out until it is.
  readonly property var items: {
    var appsRevision = DesktopEntries.applications.values.length
    var pinned = root.pinnedKeys.filter(function(id) {
      return !!DesktopEntries.byId(id)
    })
    return DockModel.orderItems(DockModel.buildItems(pinned, root.trackedWindows, appImages.results), root.order)
  }

  readonly property var itemsByKey: {
    var byKey = Object.create(null)
    for (var i = 0; i < root.items.length; i++) byKey[root.items[i].key] = root.items[i]
    return byKey
  }

  function itemFor(key) {
    return root.itemsByKey[key] || null
  }

  // The dock's slots follow this model rather than the items list itself, so
  // a slot survives a window opening or closing instead of being rebuilt
  // under the pointer, and a reorder moves slots rather than replacing them.
  property alias itemModel: itemModel

  ListModel { id: itemModel }

  onItemsChanged: syncItemModel()

  function shownKeys() {
    return root.items.map(function(item) { return item.key })
  }

  function syncItemModel() {
    var keys = root.items.map(function(item) { return item.key })
    for (var i = 0; i < keys.length; i++) {
      if (i < itemModel.count && itemModel.get(i).key === keys[i]) continue
      var found = -1
      for (var j = i + 1; j < itemModel.count; j++) {
        if (itemModel.get(j).key === keys[i]) { found = j; break }
      }
      if (found >= 0) itemModel.move(found, i, 1)
      else itemModel.insert(i, { key: keys[i] })
    }
    if (itemModel.count > keys.length) itemModel.remove(keys.length, itemModel.count - keys.length)
  }

  function entryFor(item) {
    return item ? DesktopEntries.byId(item.key) : null
  }

  function nameFor(item) {
    if (!item) return ""
    var entry = entryFor(item)
    return (entry && (root.appLibrary ? root.appLibrary.entryName(entry) : entry.name)) || item.key
  }

  function iconFor(item) {
    var entry = entryFor(item)
    if (entry) {
      var icon = entry.icon || DockModel.normalizeId(entry.id)
      return root.appLibrary ? root.appLibrary.iconSource(icon) : Quickshell.iconPath(icon, true)
    }
    var appImageIcon = appImages.iconFor(item)
    if (appImageIcon) return appImageIcon
    // Window keys identify windows. Use the generic theme icon without a thumbnail.
    return Quickshell.iconPath("application-x-executable", true)
  }

  function launch(item) {
    root.launchEntry(entryFor(item))
  }

  function launchEntry(entry) {
    if (entry && root.appLibrary) root.appLibrary.launch(entry.id, entry.name)
  }

  function inspectLauncher(item, callback) {
    var entry = root.entryFor(item)
    if (entry) launcherLookup.createObject(root, { appId: entry.id, completed: callback })
  }

  function showLauncher(uri) {
    if (uri) Quickshell.execDetached(["/usr/bin/python",
      decodeURIComponent(String(Qt.resolvedUrl("DesktopLauncher.py")).slice("file://".length)), "--show", uri])
  }

  Component {
    id: launcherLookup

    Process {
      required property string appId
      required property var completed

      command: ["/usr/bin/python", decodeURIComponent(String(Qt.resolvedUrl("DesktopLauncher.py")).slice("file://".length)), appId]
      running: true
      stdout: StdioCollector { id: launcherOutput }
      onExited: function(exitCode) {
        completed(exitCode === 0 ? launcherOutput.text.trim() : "")
        destroy()
      }
    }
  }

  function openFiles(key, uris) {
    var entry = root.entryFor(root.itemFor(key))
    if (entry) Quickshell.execDetached(["uwsm-app", "--", "gtk-launch", "--", entry.id + ".desktop"].concat(uris))
  }

  function activate(item) {
    if (!item) return
    if (item.windows.length === 0) {
      activationQuery.appKey = ""
      root.launch(item)
      return
    }
    if (item.windows.length === 1) {
      root.bringForward(item.windows[0])
      return
    }
    // The compositor's current history includes focus changes from outside
    // the Dock and remains available after a shell restart.
    activationQuery.appKey = item.key
    activationQuery.running = true
  }

  Process {
    id: activationQuery

    property string appKey: ""
    command: ["hyprctl", "-j", "clients"]
    stdout: StdioCollector { id: activationOutput }

    onExited: function(exitCode) {
      var item = appKey ? root.itemFor(appKey) : null
      if (!item || item.windows.length === 0) return
      var clients = null
      if (exitCode === 0) {
        try { clients = JSON.parse(activationOutput.text) } catch (error) {}
      }
      var monitor = root.compositor ? root.compositor.focusedMonitor : null
      var workspaceId = monitor && monitor.activeWorkspace ? monitor.activeWorkspace.id : -1
      var index = DockModel.pickWindow(item.windows.map(function(window) {
        return { address: window.address, workspaceId: window.workspaceId, minimized: window.minimized,
          activated: window.toplevel.activated }
      }), workspaceId, clients)
      root.bringForward(item.windows[index])
    }
  }

  // A window the dock brings forward lands on top of the others, focused; a
  // minimized one first comes back to the workspace in front of the user.
  function bringForward(window) {
    activationQuery.appKey = ""
    var address = String(window.address || "")
    if (!address) {
      window.toplevel.activate()
      return
    }
    if (address.indexOf("0x") !== 0) address = "0x" + address
    var target = "window = \"address:" + address + "\""
    var steps = []
    var after = []
    if (window.minimized) {
      var monitor = root.compositor ? root.compositor.focusedMonitor : null
      var workspace = monitor && monitor.activeWorkspace ? monitor.activeWorkspace.id : -1
      if (!(workspace >= 1)) return
      // A restored window is simply there again, without animating in.
      steps.push("hl.dsp.window.set_prop({ prop = \"no_anim\", value = \"1\", " + target + " })")
      steps.push("hl.dsp.window.move({ workspace = \"" + workspace + "\", follow = false, " + target + " })")
      after.push("hl.dsp.window.set_prop({ prop = \"no_anim\", value = \"unset\", " + target + " })")
    }
    steps.push("hl.dsp.focus({ " + target + " })")
    steps.push("hl.dsp.window.alter_zorder({ mode = \"top\", " + target + " })")
    // Move, focus and raise in one compositor call so the original cursor
    // setting is restored before Hyprland handles another input event.
    var script = [
      "local noWarps = hl.get_config('cursor.no_warps')",
      "if not noWarps then hl.config({ cursor = { no_warps = true } }) end",
      "local ok, err = pcall(function()",
      "  for _, action in ipairs({ " + steps.join(", ") + " }) do",
      "    local result = hl.dispatch(action)",
      "    assert(result.ok, result.error)",
      "  end",
      "end)",
      "if not noWarps then hl.config({ cursor = { no_warps = noWarps } }) end",
      "if not ok then error(err) end"
    ].join("\n")
    var command = "hyprctl eval " + Util.shellQuote(script)
    // Keep animation disabled until the compositor has finished restoring the window.
    const restoreDelaySeconds = 0.4
    if (after.length > 0) command += "; sleep " + restoreDelaySeconds + "; " + after.map(function(step) {
      return "hyprctl dispatch " + Util.shellQuote(step)
    }).join("; ")
    Util.execDetached(command)
  }

  function quit(item) {
    if (!item) return
    var windows = item.windows.slice()
    for (var i = 0; i < windows.length; i++) windows[i].toplevel.close()
  }

  DockForceQuit {
    id: forceQuit

    trackedWindows: root.trackedWindows
    pinnedKeys: root.pinnedKeys
  }

  DockAppImages {
    id: appImages

    trackedWindows: root.trackedWindows
  }

  function openApps() {
    if (root.shell && root.manifest) root.shell.summon(root.manifest.id, "{}")
  }

  DockSettingsPanel {
    id: settingsPanel
    dock: root
  }

  readonly property var pinnedKeys: preferences.pinnedIds

  function isPinned(key) {
    return root.pinnedKeys.indexOf(key) >= 0
  }

  // Moves an app to a slot in the dock's order, pinning it there; the pins are
  // saved in the new order. The index counts the slots once the app has left
  // its own.
  function placeAt(key, index) {
    if (!key) return
    root.order = DockModel.orderWithKeyAt(root.shownKeys(), key, index)
    var pinned = Object.create(null)
    root.pinnedKeys.forEach(function(other) { pinned[other] = true })
    pinned[key] = true
    preferences.setPinnedIds(DockModel.pinsInOrder(root.order, pinned, root.pinnedKeys))
  }

  function moveItem(fromIndex, toIndex) {
    if (fromIndex !== toIndex) root.placeAt(root.shownKeys()[fromIndex], toIndex)
  }

  // An app dropped before the slot at index, counted as the slots stand.
  function pinAt(key, index) {
    var from = root.shownKeys().indexOf(key)
    root.placeAt(key, from >= 0 && from < index ? index - 1 : index)
  }

  // Keeping an app in the dock puts it at the end; taking one out leaves it in
  // its slot while it still runs.
  function setPinned(key, pinned) {
    if (!key) return
    if (pinned) {
      root.placeAt(key, root.shownKeys().length)
    } else {
      preferences.unpin(key)
    }
  }

  function refresh() {
    if (root.compositor) {
      root.compositor.refreshWorkspaces()
      root.compositor.refreshToplevels()
    }
    root.scheduleDockLayerRefresh()
  }

  Component.onCompleted: {
    syncItemModel()
    blurLayerSetup.request()
  }

  Connections {
    target: root.compositor
    function onRawEvent(event) {
      var name = event ? String(event.name) : ""
      if (name === "custom") {
        if (event.data === DockBlur.blurStateEvent + "true") root.systemBlurEnabled = true
        else if (event.data === DockBlur.blurStateEvent + "false") root.systemBlurEnabled = false
        return
      }
      // Hyprland's window and workspace lists do not follow fullscreen on
      // their own.
      if (name === "configreloaded" || name === "fullscreen") root.refresh()
      if (name === "configreloaded") blurLayerSetup.request()
      if ((name === "openlayer" || name === "closelayer")
        && event.data !== PanelBlur.backdropNamespace && event.data !== DockBlur.systemBackdropNamespace)
        root.scheduleDockLayerRefresh()
    }
  }

  ShellIpc {
    target: "omarchy.dock"

    // The layout commands call this after changing a workspace's mode.
    function refresh(): void { root.refresh() }
    function apps(): void {
      if (root.shell && root.manifest) root.shell.toggle(root.manifest.id, "{}")
    }
  }

  // The compositor can offset the Dock when surfaces share a screen edge.
  property var dockLayers: ({})
  readonly property bool blurLayerReady: blurLayerSetup.ready

  function refreshDockLayers() {
    root.dockLayers = ({})
    dockLayerQuery.running = true
  }

  function scheduleDockLayerRefresh() {
    dockLayerRefresh.restart()
  }

  Timer {
    id: dockLayerRefresh

    // Coalesce placement and size changes before asking Hyprland for layers.
    readonly property int debounceMs: 60
    interval: debounceMs
    onTriggered: dockLayerQuery.running = true
  }

  Process {
    id: blurLayerSetup

    property bool ready: false
    property bool pending: false

    command: ["hyprctl", "eval", PanelBlur.setupCommand() + DockBlur.systemLayerSetupCommand()]

    function request() {
      if (running) pending = true
      else running = true
    }

    onExited: {
      // Give Hyprland the stacking rule before the first backdrop maps.
      ready = true
      if (!pending) return
      pending = false
      running = true
    }
  }

  Process {
    id: dockLayerQuery

    command: ["hyprctl", "-j", "layers"]
    stdout: StdioCollector { id: dockLayerOutput }
    onExited: function(exitCode) {
      if (exitCode !== 0) return
      try { root.dockLayers = JSON.parse(dockLayerOutput.text) } catch (error) {}
    }
  }

  // The grid holds the pointer and reports where it is, and the dock on that
  // screen shows where the app would land.
  function dockOn(screen) {
    var windows = docks.instances
    for (var i = 0; i < windows.length; i++) {
      var target = windows[i].instance || windows[i]
      if (target && target.screen === screen) return target
    }
    return null
  }

  function moveExternalDrag(screen, x, y) {
    var windows = docks.instances
    for (var i = 0; i < windows.length; i++) {
      var target = windows[i].instance || windows[i]
      if (!target) continue
      if (target.screen === screen) target.moveExternalDrag(x, y)
      else target.endExternalDrag()
    }
  }

  function dropExternalDrag(screen, x, y, key) {
    var target = root.dockOn(screen)
    if (target) target.dropExternalDrag(x, y, key)
    root.endExternalDrag()
  }

  function endExternalDrag() {
    var windows = docks.instances
    for (var i = 0; i < windows.length; i++) {
      var target = windows[i].instance || windows[i]
      if (target) target.endExternalDrag()
    }
  }

  property Component dockWindowComponent: null

  Component {
    id: defaultDockWindow

    QtObject {
      required property var modelData
      property var instance: null

      Component.onCompleted: {
        var component = Qt.createComponent(Qt.resolvedUrl("DockWindow.qml"), Component.PreferSynchronous)
        if (component && component.status === Component.Ready)
          instance = component.createObject(root, { screen: modelData, dock: root })
        else if (component)
          console.warn("DogeDock: could not load DockWindow.qml: " + component.errorString())
      }
      Component.onDestruction: {
        if (instance) instance.destroy()
      }
    }
  }

  Variants {
    id: docks
    // Wait for the initial settings before the surfaces claim workspace space.
    model: preferences.ready ? Quickshell.screens : []

    delegate: root.dockWindowComponent || defaultDockWindow
  }

}
