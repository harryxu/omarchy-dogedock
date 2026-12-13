import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons as Commons
import "DogeDock" as Doge
import "DogeDock/IconGeometry.js" as Geometry

ShellRoot {
  id: test

  readonly property string fixture: Quickshell.env("DOGEDOCK_TEST_ROOT")
  readonly property int appPid: Number(Quickshell.env("DOGEDOCK_TEST_APP_PID"))
  readonly property int titleMatchedPid: Number(Quickshell.env("DOGEDOCK_TEST_TITLE_MATCHED_PID"))
  readonly property string firstPath: fixture + "/First # extension"
  readonly property string secondPath: fixture + "/Second"
  readonly property var trash: dock.extensions.instanceFor("trash")
  readonly property var first: external.instanceFor("example.first")
  readonly property string multiPath: fixture + "/Multi"
  readonly property var multi: external.instanceFor("example.multi")
  readonly property string firstFolder: fixture + "/First # folder % ready"
  readonly property string secondFolder: fixture + "/Second folder"
  readonly property string missingFolder: fixture + "/Unavailable <folder>"
  readonly property var folders: dock.extensions.instanceFor("folders")
  readonly property string helloPath: fixture + "/Hello # extension %"
  readonly property var hello: dock.extensions.instanceFor("helloext")
  readonly property var wallpaper: dock.extensions.instanceFor("wallpaper")
  readonly property var superSwitcher: dock.extensions.instanceFor("super-switcher")
  readonly property string wallpaperDirectory: fixture + "/Pictures # 100%"
  readonly property string firstImage: wallpaperDirectory + "/A # first.png"
  readonly property string secondImage: wallpaperDirectory + "/B % second.PNG"
  readonly property string thirdImage: wallpaperDirectory + "/C third.png"
  property string menuStepStart: ""
  readonly property string menuImage: fixture + "/Menu # image.png"
  readonly property string droppedImage: fixture + "/Drop # image.png"
  readonly property string menuDirectory: fixture + "/Menu # directory"
  property var originalHelloView: null
  property var secondDock: null
  property var originalFirst: null
  property string projectsKey: ""
  property int step: 0
  property int attempts: 0

  QtObject {
    id: testCompositor

    property var toplevels: ({ values: [] })
    property var focusedMonitor: null
    signal rawEvent(var event)

    function setToplevels(list) { toplevels = { values: list } }
    function refreshWorkspaces() {}
    function refreshToplevels() {}
  }

  Component {
    id: testExplicitBackdrop

    QtObject {
      readonly property string backdropNamespace: "harryxu-panel-blur-backdrop"
    }
  }

  Component {
    id: testSystemBackdrop

    QtObject {
      readonly property string backdropNamespace: "dogedock-system-backdrop"
    }
  }

  Component {
    id: testDockSurface

    Doge.DockView {
      required property var modelData

      width: 1280
      height: 800
      dock: test.dockService
      screen: modelData
      explicitBackdrop: testExplicitBackdrop
      systemBackdrop: testSystemBackdrop
    }
  }

  Doge.Dock {
    id: dock

    shell: shellApi
    manifest: ({ id: "harryxu.dogedock" })
    compositor: testCompositor
    dockWindowComponent: testDockSurface
  }

  component AppWindow: QtObject {
    property string appId: "dogedock-test-text"
    property string title
    property int activations: 0
    property int closes: 0

    function activate() { activations += 1 }
    function close() { closes += 1 }
  }

  AppWindow { id: firstWindow; title: "Notes <draft>" }
  AppWindow { id: secondWindow; appId: "DogedockFixtureEditor"; title: "Checklist" }
  AppWindow { id: titleMatchedWindow; appId: ""; title: "Test Editor" }

  FileView {
    id: activationScript
    path: test.fixture + "/hyprland-activation.lua"
    watchChanges: true
    printErrors: false

    onFileChanged: reload()
  }

  FileView {
    id: settingsRule
    path: test.fixture + "/hyprland-settings.lua"
    watchChanges: true
    printErrors: false

    onFileChanged: reload()
  }

  FileView {
    id: privateFixtureSettings
    path: Quickshell.env("XDG_CONFIG_HOME") + "/harryxu.dogedock/settings.json"
    atomicWrites: true
    printErrors: false
    property var savedSettings

    onLoaded: savedSettings = JSON.parse(text())
  }

  FileView {
    id: shellFixtureSettings
    path: Quickshell.env("HOME") + "/.config/omarchy/shell.json"
    watchChanges: true
    onFileChanged: reload()
  }

  FileView {
    id: hyprlandFixtureSettings

    path: Quickshell.env("XDG_CONFIG_HOME") + "/hypr/hyprland.lua"
    atomicWrites: true
    property bool saved: false

    onSaved: saved = true
  }

  FileView {
    id: installedPlugins
    path: test.fixture + "/installed-plugins.json"
    blockWrites: true
  }

  FileView {
    id: mimeDefaults
    path: Quickshell.env("XDG_CONFIG_HOME") + "/mimeapps.list"
    atomicWrites: true
    property bool saved: false

    onSaved: saved = true
  }

  FileView {
    id: switcherBackground
    path: Quickshell.env("XDG_CONFIG_HOME") + "/omarchy/super-switcher-background-mode"
    property string value: ""
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: value = text().trim()
  }

  FileView {
    id: switcherOutline
    path: Quickshell.env("XDG_CONFIG_HOME") + "/omarchy/super-switcher-border-width"
    property string value: ""
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: value = text().trim()
    onLoadFailed: value = ""
  }

  Window {
    id: testWindow

    width: 1280
    height: 800
    visible: true

    Doge.DockView {
      id: extensionWindow

      anchors.fill: parent
      dock: test.dockService
      screen: Quickshell.screens[0]
      explicitBackdrop: testExplicitBackdrop
      systemBackdrop: testSystemBackdrop
    }
  }

  Doge.DockFileDrop {
    id: fileDrop

    appIds: ["dogedock-test-text", "missing"]
    slotAt: function() { return null }
  }

  Component {
    id: additionalDock

    Doge.DockView {
      width: 1280
      height: 800
      dock: test.dockService
      screen: Quickshell.screens[0]
      explicitBackdrop: testExplicitBackdrop
      systemBackdrop: testSystemBackdrop
    }
  }

  Doge.DockExtensionIcon {
    id: customRenderer

    width: 32
    height: 32
    icon: null
  }

  Component {
    id: testIcon

    Item {
      required property var icon
      readonly property string value: icon.value
    }
  }

  Component {
    id: invalidIcon

    QtObject { required property var icon }
  }

  readonly property Item dockService: dock

  QtObject {
    id: shellApi

    property alias appLibrary: library
    property var toggledMenu: []

    function toggle(id, payload) {
      toggledMenu = [id, payload]
      launcher.open()
    }
  }

  QtObject {
    id: library

    property var launched: []
    property var removed: []
    property string lastIconRequest: ""
    readonly property var entries: [{ id: "editor", name: "Text Editor" }, { id: "browser", name: "Web Browser" }]
    signal appsChanged()

    function sortedEntries(query) {
      return entries.filter(function(entry) {
        return entry.name.toLowerCase().includes(query.toLowerCase())
      }).map(function(entry) { return { entry: entry } })
    }
    function refreshIcons() {}
    function iconSource(icon) {
      lastIconRequest = String(icon || "")
      return ""
    }
    function entryName(entry) { return entry.name }
    function launch(id, name) { launched = [id, name] }
    function remove(id, name) { removed = [id, name] }
  }

  Doge.AppGrid {
    id: launcher

    shell: shellApi
    service: dock
  }

  Doge.DockExtensions {
    id: external

    configured: [
      { path: test.firstPath },
      test.fixture + "/Duplicate",
      test.fixture + "/Invalid icons",
      test.fixture + "/Reserved",
      { path: test.secondPath, enabled: false }
    ]
  }

  function findItem(item, matches) {
    if (matches(item)) return item
    for (var child of item.children) {
      var match = findItem(child, matches)
      if (match) return match
    }
    return null
  }

  function findControl(item, propertyName, value) {
    return findItem(item, function(item) { return item[propertyName] === value && typeof item.clicked === "function" })
  }

  function appImageLauncherRow() {
    return findItem(extensionWindow, function(view) {
      return view.visible && view.objectName === "createAppImageLauncher"
    })
  }

  function findAction(item, accessibleName) {
    return findItem(item, function(item) {
      return item.Accessible && item.Accessible.name === accessibleName && typeof item.clicked === "function"
    })
  }

  function expect(condition, message) {
    if (!condition) throw new Error(message)
  }

  function findNamedObject(item, name) {
    if (item.objectName === name) return item
    for (var child of item.children || []) {
      var match = findNamedObject(child, name)
      if (match) return match
    }
    for (var data of item.data || []) if (data.objectName === name) return data
    return null
  }

  function chooseDirectory(path) {
    var picker = findNamedObject(dock.settingsPanel.contentItem, "extensionDirectoryPicker")
    expect(picker, "The Folders settings should offer a directory picker")
    picker.open()
    picker.selectedFolder = Commons.Util.fileUrl(path)
    picker.accepted()
    picker.close()
  }

  function importDirectory(path) {
    var picker = findNamedObject(dock.settingsPanel.contentItem, "externalExtensionPicker")
    expect(picker, "Extensions should offer an external directory picker")
    picker.open()
    picker.selectedFolder = Commons.Util.fileUrl(path)
    picker.accepted()
    picker.close()
  }

  function folderSlot(path) {
    return findItem(extensionWindow, function(item) { return item.iconKey && item.displayName === path })
  }

  function trashSlot() {
    return findItem(extensionWindow, function(item) { return item.iconKey && item.extensionId === "trash" })
  }

  function wallpaperSlot() {
    return findItem(extensionWindow, function(item) { return item.iconKey && item.extensionId === "wallpaper" })
  }

  function dropOnWallpaper(paths) {
    var slot = wallpaperSlot()
    expect(slot && slot.dropExtensionKey === slot.iconKey, "The Wallpaper icon should accept file drops")
    var area = findItem(extensionWindow, function(item) { return typeof item.filesDropped === "function" })
    area.filesDropped(slot, paths.map(Commons.Util.fileUrl))
  }

  function folderAction(text) {
    return extensionWindow.popup.anchoredView?.menuActions.find(function(action) { return action.text === text })
  }

  function browseControl(name) {
    return findNamedObject(extensionWindow, "extensionBrowse" + name)
  }

  function folderPaths() {
    var paths = []
    for (var i = 0; i < dock.extensions.model.count; i++) {
      var row = dock.extensions.model.get(i)
      if (row.extensionId === "folders") paths.push(dock.extensions.iconFor(row.iconKey).tooltip)
    }
    return paths.join("|")
  }

  function visibleIds(loader) {
    var ids = []
    for (var i = 0; i < loader.model.count; i++) ids.push(loader.model.get(i).extensionId)
    return ids.join(",")
  }

  readonly property var checks: [
    { name: "wait for Hyprland before opening Dock settings", run: function() {
      var panel = dock.settingsPanel
      panel.open(Quickshell.screens[0])
      expect(!panel.visible, "Settings should stay hidden until the window rule is registered")
      return true
    }},
    { name: "open Dock settings with a scoped rule at the preferred size", run: function() {
      var panel = dock.settingsPanel
      if (!panel.visible) return false
      var script = settingsRule.text()
      if (!script) return false
      expect(script.includes('org[.]quickshell') && script.includes('^DogeDock Settings$')
        && script.includes('float = true'), "The rule should float the Dock settings window only")
      var size = [Math.round(panel.implicitWidth), Math.round(panel.implicitHeight)]
      expect(script.includes('size = { ' + size.join(', ') + ' }'),
        "The rule should use the panel's preferred size")
      panel.close()
      return true
    }},
    { name: "read and save general Dock settings", run: function() {
      if (dock.preferences.position !== "left" || !trash || !folders || folderPaths() !== fixture + "/home/Downloads") return false
      expect(!dock.preferences.autohide && dock.preferences.sizeLevel === 3, "The Dock should apply saved settings and defaults")
      expect(!hello && !dock.extensions.sourceFor(helloPath), "The example must not install automatically")
      expect(dock.extensions.entries.length === 2, "Fresh settings enable Trash and Folders with Downloads")
      dock.preferences.setPosition("right")
      dock.preferences.setAutohide(true)
      dock.preferences.setSizeLevel(6)
      return true
    }},
    { name: "reconcile queued Dock settings writes", run: function() {
      if (dock.preferences.position !== "right" || !dock.preferences.autohide || dock.preferences.sizeLevel !== 6) return false
      expect(extensionWindow.edgeInset === Commons.Style.spacing.md, "Changing the Dock size must preserve its screen edge inset")
      if (privateFixtureSettings.savedSettings?.sizeLevel !== 6) {
        privateFixtureSettings.reload()
        return false
      }
      dock.setExtensionEnabled("trash", false)
      return true
    }},
    { name: "save a default extension without losing the other defaults", run: function() {
      if (dock.savingExtension || trash) return false
      expect(folders && folderPaths() === fixture + "/home/Downloads", "Saving Trash must preserve default Folders settings")
      privateFixtureSettings.setText(JSON.stringify({ sizeLevel: 6, extensions: [] }))
      return true
    }},
    { name: "respect an explicitly empty extension list", run: function() {
      if (dock.extensions.entries.length !== 0 || trash || folders) return false
      privateFixtureSettings.setText(JSON.stringify({
        sizeLevel: 6,
        future: "preserve this",
        extensions: JSON.parse(Quickshell.env("DOGEDOCK_TEST_EXTENSIONS"))
      }))
      return true
    }},
    { name: "center visible icon artwork and ignore faint shadows", run: function() {
      var pixels = new Uint8Array(4 * 4 * 4)
      expect(Geometry.alphaBounds(pixels, 4, 4) === null, "Transparent artwork should have no bounds")
      pixels[3] = 31
      pixels[(1 * 4 + 1) * 4 + 3] = 32
      pixels[(2 * 4 + 1) * 4 + 3] = 255
      var bounds = Geometry.alphaBounds(pixels, 4, 4)
      expect(bounds && bounds.x === 1 && bounds.y === 1 && bounds.width === 1 && bounds.height === 2,
        "Only visible artwork should contribute to the bounds")
      var placement = Geometry.placement(bounds, 4, 20)
      expect(placement.size === 40 && placement.x === -5 && placement.y === -10,
        "The longest side should fill the icon while the artwork is centered")
      return true
    }},
    { name: "draw the nine squares of the Dock's Apps icon", run: function() {
      var glyph = findNamedObject(extensionWindow, "dockAppsGlyph")
      expect(glyph, "The Dock should have an Apps icon")
      var squares = glyph.children.filter(function(item) { return item.color !== undefined })
      expect(squares.length === 9 && squares.every(function(square) {
        return square.visible && square.width > 0 && square.height > 0 && square.color.a > 0
      }), "The Dock's Apps icon should contain nine visible squares. Found " + squares.length)
      return true
    }},
    { name: "search, select and launch through the app grid", run: function() {
      expect(Commons.IpcRegistry.call("omarchy.dock", "apps", []).ran, "The existing apps IPC should be registered")
      expect(shellApi.toggledMenu.join(",") === "harryxu.dogedock,{}" && launcher.opened,
        "The apps IPC should open the DogeDock menu through the shell")
      expect(launcher.apps.length === 2, "Opening the launcher should show both fixture apps")
      launcher.setFilter("browser")
      launcher.select(10)
      expect(launcher.apps.length === 1 && launcher.selectedIndex === 0, "Search should reset and clamp selection")
      launcher.launch(launcher.selectedIndex)
      expect(!launcher.opened && library.launched.join(",") === "browser,Web Browser",
        "Launching should close the grid and send the selected desktop entry to the app library")
      launcher.open()
      expect(launcher.apps.length === 2 && launcher.filterText === "", "Reopening should reset search")
      launcher.requestUninstall(launcher.apps[0])
      launcher.cancelUninstall()
      expect(library.removed.length === 0 && launcher.opened, "Cancelling should leave the app and launcher in place")
      launcher.close()
      return true
    }},
    { name: "open the menu for a pinned app without windows", run: function() {
      var appId = firstWindow.appId
      dock.setPinned(appId, true)
      var slot = findItem(extensionWindow, function(item) { return item.appId === appId })
      expect(slot && !slot.running, "The pinned app should have a slot without any windows")
      extensionWindow.popup.openAppMenu(dock.itemFor(appId), slot)
      return true
    }},
    { name: "launch the pinned app from Open at the end of its menu", run: function() {
      if (!extensionWindow.popup.launcherUri) return false
      var menu = findNamedObject(extensionWindow, "dockActionMenu")
      var openRow = findItem(menu, function(item) {
        return item.visible && item.text === Commons.I18n.t("dock.open") && typeof item.triggered === "function"
      })
      expect(openRow, "The menu should offer Open for an app without windows")
      var rows = openRow.parent.children.filter(function(item) { return item.visible && item.height > 0 })
      expect(rows[rows.length - 1] === openRow, "Open should follow the other actions, including Show Launcher")
      openRow.children.find(function(item) { return typeof item.clicked === "function" }).clicked(null)
      expect(!extensionWindow.popup.open && library.launched.join(",") === firstWindow.appId + ",Test Editor",
        "Open should launch the selected desktop entry and close the menu")
      dock.setPinned(firstWindow.appId, false)
      return true
    }},
    { name: "track directly launched AppImages and an unrelated helper", run: function() {
      testCompositor.setToplevels([
        { wayland: { appId: "portable-editor", title: "Portable Editor" },
          workspace: { id: 1 }, lastIpcObject: { pid: 101 } },
        { wayland: { appId: "background-helper", title: "Background helper" },
          workspace: { id: 1 }, lastIpcObject: { pid: 102 } },
        { wayland: { appId: "dogedock-test-no-thumbnail", title: "Portable app without an icon" },
          workspace: { id: 1 }, lastIpcObject: { pid: 103 } },
      ])
      return true
    }},
    { name: "use a fixed theme icon for an AppImage without a thumbnail", run: function() {
      var item = dock.itemFor("dogedock-test-no-thumbnail")
      if (!item) return false
      expect(!dock.entryFor(item) && dock.appImages.launchableFor(item),
        "An AppImage without a thumbnail should still be eligible for launcher creation")
      library.lastIconRequest = ""
      var icon = String(dock.iconFor(item))
      expect(library.lastIconRequest === "", "The window key reached the app library's icon resolver")
      expect(icon === String(Quickshell.iconPath("application-x-executable", true)),
        "The icon should come from the fixed theme fallback")
      return true
    }},
    { name: "show the AppImage icon and offer to create a launcher", run: function() {
      var item = dock.itemFor("portable-editor")
      if (!item) return false
      expect(item.windows.length === 1 && !item.pinned && !dock.entryFor(item),
        "The running AppImage should have a slot without a desktop entry")
      var icon = String(dock.iconFor(item))
      expect(decodeURI(icon).startsWith("file://" + test.fixture + "/runtime/dogedock-appimages/")
        && icon.endsWith(".png"), "The Dock should use a PNG thumbnail from the runtime directory")
      var artwork = findItem(extensionWindow, function(view) {
        return view.status === Image.Ready && decodeURI(String(view.source)) === decodeURI(icon)
      })
      if (!artwork) return false
      expect(!dock.itemFor("background-helper"), "The unrelated helper should stay hidden")
      var slot = findItem(extensionWindow, function(view) { return view.appId === item.key })
      extensionWindow.popup.openAppMenu(item, slot)
      var row = appImageLauncherRow()
      expect(row, "An unregistered AppImage should offer to create a launcher")
      row.children.find(function(view) { return typeof view.clicked === "function" }).clicked(null)
      return true
    }},
    { name: "preview the AppImage launcher and cancel without writing it", run: function() {
      var creator = dock.appImages
      if (!creator.request) return false
      var dialog = findNamedObject(creator, "appImageLauncherDialog")
      expect(dialog, "The launcher confirmation should be open")
      var source = String(dock.iconFor(dock.itemFor("portable-editor")))
      var icon = findItem(dialog.contentItem, function(view) {
        return view.status === Image.Ready && String(view.source) === source
      })
      if (!icon) return false
      expect(creator.request.name === "Portable Editor"
        && creator.request.source === test.fixture + "/Portable # Editor 100%.AppImage"
        && creator.request.destination.startsWith(test.fixture + "/data/applications/portable-editor-"),
        "The preview should identify the application, executable, and launcher destination")
      creator.dismiss()
      var item = dock.itemFor("portable-editor")
      extensionWindow.popup.openAppMenu(item, findItem(extensionWindow, function(view) { return view.appId === item.key }))
      appImageLauncherRow().triggered()
      return true
    }},
    { name: "create the AppImage launcher on confirmation", run: function() {
      if (!dock.appImages.request) return false
      expect(!dock.entryFor(dock.itemFor("portable-editor")), "Cancelling should leave the AppImage unregistered")
      dock.appImages.confirm()
      return true
    }},
    { name: "match the running AppImage to the launcher so it can be kept in the Dock", run: function() {
      var item = dock.items.find(function(candidate) {
        return candidate.windows.length && candidate.windows[0].pid === 101
      })
      if (!item || !dock.entryFor(item)) return false
      dock.iconFor(item)
      expect(library.lastIconRequest === dock.entryFor(item).icon,
        "A registered AppImage should resolve the icon declared in its desktop entry")
      var slot = findItem(extensionWindow, function(view) { return view.appId === item.key })
      if (!slot) return false
      extensionWindow.popup.openAppMenu(item, slot)
      expect(!appImageLauncherRow(), "An AppImage with a launcher should no longer offer to create one")
      var keep = findItem(extensionWindow, function(view) {
        return view.visible && view.text === Commons.I18n.t("dock.keepInDock")
      })
      expect(keep, "The launcher should make Keep in Dock available")
      return true
    }},
    { name: "open the directory of the user AppImage launcher from the Dock menu", run: function() {
      var row = findItem(extensionWindow, function(view) {
        return view.visible && view.objectName === "showAppLauncher"
      })
      if (!row) return false
      var key = extensionWindow.popup.menuAppKey
      row.children.find(function(view) { return typeof view.clicked === "function" }).clicked(null)
      expect(!extensionWindow.popup.open, "Opening the launcher directory should close the menu")
      testCompositor.setToplevels([])
      expect(!dock.itemFor(key), "The unpinned AppImage slot should close with its window")
      return true
    }},
    { name: "list app windows above actions and activate the selected window", run: function() {
      var appId = firstWindow.appId
      testCompositor.setToplevels([
        { wayland: firstWindow, workspace: { id: 1 } },
        { wayland: secondWindow, workspace: { id: 2 } },
      ])
      var slot = findItem(extensionWindow, function(item) { return item.appId === appId })
      expect(slot, "The running app should have a Dock slot")
      extensionWindow.popup.openAppMenu(dock.itemFor(appId), slot)
      var menu = findNamedObject(extensionWindow, "dockActionMenu")
      var firstRow = findItem(menu, function(item) { return item.text === firstWindow.title && typeof item.triggered === "function" })
      var secondRow = findItem(menu, function(item) { return item.text === secondWindow.title && typeof item.triggered === "function" })
      expect(menu.visible && firstRow && secondRow, "The menu should show titles from both workspaces")
      var rows = firstRow.parent.children.filter(function(item) { return item.visible && typeof item.triggered === "function" })
      expect(rows[0] === firstRow && rows[1] === secondRow && rows.length > 2, "Window rows should precede app actions")
      expect(rows.some(function(item) { return item.text === Commons.I18n.t("dock.newWindow") })
        && !rows.some(function(item) { return item.text === Commons.I18n.t("dock.open") }),
        "A running app should offer New Window instead of Open")
      secondWindow.title = firstWindow.title
      expect(secondRow.text === firstWindow.title, "An open menu should follow window title changes")
      secondRow.children.find(function(item) { return typeof item.clicked === "function" }).clicked(null)
      expect(!extensionWindow.popup.open && firstWindow.activations === 0 && secondWindow.activations === 1,
        "Choosing a row should close the menu and activate its window, even with duplicate titles")
      extensionWindow.popup.openAppMenu(dock.itemFor(appId), slot)
      testCompositor.setToplevels(testCompositor.toplevels.values.slice(1))
      expect(menu.item.windows.length === 1 && menu.item.windows[0].toplevel === secondWindow,
        "Closed windows should leave the open menu")
      testCompositor.setToplevels([])
      expect(!extensionWindow.popup.open, "The menu should close when the unpinned app leaves the Dock")
      return true
    }},
    { name: "request app activation after its second window was focused outside the Dock", run: function() {
      testCompositor.setToplevels([
        { address: "b1", wayland: firstWindow, workspace: { id: 1 } },
        { address: "b2", wayland: secondWindow, workspace: { id: 1 } },
      ])
      dock.activate(dock.itemFor(firstWindow.appId))
      return true
    }},
    { name: "bring forward the window most recently focused outside the Dock", run: function() {
      var script = activationScript.text()
      if (!script) return false
      expect(script.includes('hl.dsp.focus({ window = "address:0xb2" })'),
        "Clicking the app should focus its second window after b1, b2, a")
      testCompositor.setToplevels([])
      return true
    }},
    { name: "remember the process of a pinned running app", run: function() {
      testCompositor.setToplevels([
        { address: "c1", wayland: firstWindow, workspace: { id: 1 }, lastIpcObject: { pid: test.appPid } },
        { address: "c2", wayland: secondWindow, workspace: { id: 2 }, lastIpcObject: { pid: test.appPid } },
        { address: "c3", wayland: titleMatchedWindow, workspace: { id: 1 }, lastIpcObject: { pid: test.titleMatchedPid } },
      ])
      dock.setPinned(firstWindow.appId, true)
      var slot = findItem(extensionWindow, function(item) { return item.appId === firstWindow.appId })
      var item = dock.itemFor(firstWindow.appId)
      expect(item.windows.length === 3, "Title-matched windows should still be grouped in the Dock")
      extensionWindow.popup.openAppMenu(item, slot)
      return true
    }},
    { name: "give Quit the larger target and keep Force Quit in its own button", run: function() {
      if (!extensionWindow.popup.forceQuitTargets.length) return false
      expect(extensionWindow.popup.forceQuitTargets.length === 1 && extensionWindow.popup.forceQuitTargets[0][0] === test.appPid,
        "Force Quit should only offer the process matched by desktop entry ID and startup class")
      var menu = findNamedObject(extensionWindow, "dockActionMenu")
      var forceButton = findControl(menu, "tooltipText", dock.forceQuit.label)
      var quitRow = findItem(menu, function(item) { return item.visible && item.text === Commons.I18n.t("dock.quit") && typeof item.triggered === "function" })
      expect(forceButton && forceButton.visible && quitRow && forceButton.parent === quitRow.parent, "The two actions should be visible on the same row")
      expect(forceButton.iconText && !forceButton.text && forceButton.width === forceButton.height,
        "Force Quit should use a square icon button with its label in the tooltip")
      expect(quitRow.width > forceButton.width && Math.abs(quitRow.width + forceButton.width - quitRow.parent.width) < 1,
        "Expected Quit to fill the remaining width. Quit: " + quitRow.width + ", Force Quit: " + forceButton.width + ", row: " + quitRow.parent.width)
      quitRow.children.find(function(item) { return typeof item.clicked === "function" }).clicked(null)
      expect(firstWindow.closes === 1 && secondWindow.closes === 1 && titleMatchedWindow.closes === 1 && !dock.forceQuit.request,
        "Ordinary Quit should request a close from each grouped window")
      return true
    }},
    { name: "discard force quit targets that lose their direct app match", run: function() {
      var remembered = dock.forceQuit.remembered[test.appPid]
      if (!remembered) return false
      expect(!dock.forceQuit.remembered[test.titleMatchedPid], "Pinned apps should only remember eligible processes")
      var pending = { key: firstWindow.appId, name: "Test Editor", targets: [[test.appPid, remembered.start]] }
      var previous = testCompositor.toplevels.values
      testCompositor.setToplevels([
        { wayland: titleMatchedWindow, workspace: { id: 1 }, lastIpcObject: { pid: test.appPid } },
      ])
      dock.forceQuit.ask(Quickshell.screens[0], pending)
      expect(!dock.forceQuit.request, "A title-only match should invalidate a previously eligible target")
      testCompositor.setToplevels([])
      dock.forceQuit.ask(Quickshell.screens[0], pending)
      expect(!dock.forceQuit.request, "Closing the title-matched window should leave the old target invalid")
      testCompositor.setToplevels(previous)
      return true
    }},
    { name: "offer force quit after the pinned app closes its windows", run: function() {
      if (!dock.forceQuit.remembered[test.appPid]) return false
      testCompositor.setToplevels([])
      var slot = findItem(extensionWindow, function(item) { return item.appId === firstWindow.appId })
      expect(slot && !dock.itemFor(firstWindow.appId).windows.length, "The app should now have a pin and no windows")
      extensionWindow.popup.openAppMenu(dock.itemFor(firstWindow.appId), slot)
      return true
    }},
    { name: "cancel force quit and leave the tray process running", run: function() {
      if (!extensionWindow.popup.forceQuitTargets.length) return false
      var menu = findNamedObject(extensionWindow, "dockActionMenu")
      var action = findControl(menu, "tooltipText", dock.forceQuit.label)
      expect(action && action.visible && action.width < action.parent.width && extensionWindow.popup.forceQuitTargets.length === 1,
        "The tray-only menu should keep the compact button and offer the shared process as one target")
      action.clicked()
      expect(!extensionWindow.popup.open && dock.forceQuit.request.name === "Test Editor", "The action should ask before terminating the named app")
      dock.forceQuit.dismiss()
      expect(!dock.forceQuit.request, "Cancel should dismiss the request")
      var slot = findItem(extensionWindow, function(item) { return item.appId === firstWindow.appId })
      extensionWindow.popup.openAppMenu(dock.itemFor(firstWindow.appId), slot)
      return true
    }},
    { name: "force quit the tray process after confirmation", run: function() {
      if (!extensionWindow.popup.forceQuitTargets.length) return false
      var menu = findNamedObject(extensionWindow, "dockActionMenu")
      var action = findControl(menu, "tooltipText", dock.forceQuit.label)
      action.clicked()
      dock.forceQuit.confirm()
      dock.setPinned(firstWindow.appId, false)
      return true
    }},
    { name: "load valid extensions and skip invalid or disabled entries", run: function() {
      if (!first || !trash || trash.itemCount !== 0) return false
      var invalid = external.sourceFor(fixture + "/Invalid icons")
      if (!invalid || !invalid.error) return false
      expect(invalid.error.includes("icons"), "A declared icons property must contain an array")
      expect(visibleIds(external) === "example.first", "Only the first valid external extension should load")
      expect(decodeURIComponent(first.tooltip).includes("/First # extension/"), "The first configured directory should win")
      expect(visibleIds(dock.extensions) === "trash", "Legacy built-in ID should load")
      originalFirst = first
      var iconKey = external.model.get(0).iconKey
      external.invokeIcon(iconKey, "activate", [])
      expect(first.activations === 1, "Activation should reach the extension")
      var actions = external.actionsFor(first, external.iconFor(iconKey))
      expect(actions.length === 1 && actions[0].text === "Reset", "Only valid, unique menu actions should be shown")
      external.invokeIcon(iconKey, "triggerAction", [actions[0].id])
      expect(first.activations === 0, "Menu action should reach the extension")
      external.configured = [secondPath, firstPath]
      return true
    }},
    { name: "publish multiple icons without settings and keep instances across reorder", run: function() {
      if (visibleIds(external) !== "example.second,example.second,example.first") return false
      expect(first === originalFirst, "Reorder should preserve the active instance")
      var secondIcon = external.model.get(1).iconKey
      external.invokeIcon(secondIcon, "activate", [])
      expect(external.instanceFor("example.second").activated === "second",
        "The icons array should select icon-aware callbacks without a settings declaration")
      external.configured = [{ path: firstPath, enabled: false }, secondPath]
      var button = findControl(dock.settingsPanel.contentItem, "text", "Extensions")
      if (!button) throw new Error("Missing Extensions navigation button")
      button.clicked()
      return true
    }},
    { name: "disable Trash from the Extensions page", run: function() {
      var toggle = findControl(dock.settingsPanel.contentItem, "label", "Trash")
      if (!toggle || first || visibleIds(external) !== "example.second,example.second") return false
      expect(toggle.checked, "The Trash switch should reflect the legacy enabled entry")
      toggle.clicked()
      return true
    }},
    { name: "enable Trash again from the Extensions page", run: function() {
      if (trash || dock.savingExtension) return false
      var toggle = findControl(dock.settingsPanel.contentItem, "label", "Trash")
      expect(!toggle.checked && visibleIds(dock.extensions) === "", "Disabling should remove the Trash icon and clear the switch")
      toggle.clicked()
      return true
    }},
    { name: "offer Open and disable Empty Trash when there are no items", run: function() {
      if (!trash || !trash.confirmationSettingsReady || trash.itemCount !== 0 || trash.iconSetup.running
          || dock.savingExtension) return false
      expect(trash.confirmEmpty, "Trash confirmation should be on by default")
      var key = dock.extensions.model.get(0).iconKey
      var icon = dock.extensions.iconFor(key)
      var slot = trashSlot()
      if (!slot) return false
      extensionWindow.popup.openExtensionMenu(slot)
      var open = findControl(extensionWindow.popup.anchoredView, "text", "Open")
      var empty = findControl(extensionWindow.popup.anchoredView, "text", "Empty Trash…")
      expect(open.enabled, "Open should be available on empty Trash")
      expect(!empty.enabled, "Empty Trash should be disabled")
      expect(icon.iconName === "user-trash", "Empty Trash should have its empty icon")
      expect(!icon.iconSource || String(icon.iconSource).endsWith("/user-trash-256.png"),
        "Empty Trash should use a rendered PNG when the scalable icon is available")
      empty.clicked()
      expect(!trash.confirmation.visible, "Disabled Empty Trash should not show a confirmation")
      open.clicked()
      dock.extensions.invokeIcon(key, "dropFiles", [[
        "file:///example/keep%20spaces", "file:///example/failed", "file:///example/keep%20spaces"
      ]])
      return true
    }},
    { name: "open the compact Trash confirmation and cancel it", run: function() {
      if (!trash.canEmpty) return false
      expect(trash.icons[0].iconName === "user-trash-full", "Nonempty Trash should have its full icon")
      extensionWindow.popup.openExtensionMenu(trashSlot())
      var empty = findControl(extensionWindow.popup.anchoredView, "text", "Empty Trash…")
      expect(empty.enabled, "Empty Trash should be enabled after the drop")
      empty.clicked()
      var confirmation = trash.confirmation
      expect(!extensionWindow.popup.anchoredView && confirmation.visible && confirmation.screen === extensionWindow.screen,
        "The extension should replace its menu with a dialog on the same screen")
      expect(confirmation.implicitWidth < confirmation.screen.width && confirmation.implicitHeight < confirmation.screen.height,
        "The confirmation surface should be smaller than the screen")
      var toggle = findControl(confirmation.contentItem, "label", "Don't ask again")
      expect(toggle && !toggle.checked, "Don't ask again should start off")
      toggle.clicked()
      findControl(confirmation.contentItem, "text", "Cancel").clicked()
      expect(!confirmation.visible && trash.canEmpty && trash.confirmEmpty && !trash.savingConfirmation,
        "Cancel should close the dialog without emptying Trash or saving the preference")
      return true
    }},
    { name: "empty Trash only after accepting the extension dialog", run: function() {
      expect(trash.canEmpty && trash.itemCount === 1, "Cancel should leave the item in the Trash")
      extensionWindow.popup.openExtensionMenu(trashSlot())
      findControl(extensionWindow.popup.anchoredView, "text", "Empty Trash…").clicked()
      expect(trash.confirmation.visible, "Empty Trash should request confirmation again")
      expect(!findControl(trash.confirmation.contentItem, "label", "Don't ask again").checked,
        "Reopening the dialog should reset Don't ask again")
      findControl(trash.confirmation.contentItem, "text", "Empty Trash").clicked()
      expect(!trash.confirmation.visible && trash.confirmEmpty && !trash.savingConfirmation,
        "Confirming with the switch off should keep future confirmations enabled")
      return true
    }},
    { name: "refresh Trash state after emptying", run: function() {
      if (trash.itemCount !== 0) return false
      expect(dock.extensions.iconFor(dock.extensions.model.get(0).iconKey).iconName === "user-trash",
        "Emptying should restore the empty icon")
      dock.extensions.invokeIcon(dock.extensions.model.get(0).iconKey, "dropFiles", [["file:///example/skip-confirmation"]])
      return true
    }},
    { name: "save Don't ask again when accepting the Trash dialog", run: function() {
      if (!trash.canEmpty) return false
      extensionWindow.popup.openExtensionMenu(trashSlot())
      findControl(extensionWindow.popup.anchoredView, "text", "Empty Trash…").clicked()
      var confirmation = trash.confirmation
      findControl(confirmation.contentItem, "label", "Don't ask again").clicked()
      findControl(confirmation.contentItem, "text", "Empty Trash").clicked()
      expect(!confirmation.visible && trash.operation.running, "Confirming should start the empty operation")
      return true
    }},
    { name: "reload the Trash extension after opting out of confirmation", run: function() {
      if (trash.savingConfirmation || trash.itemCount !== 0) return false
      expect(!trash.confirmEmpty, "Accepting with Don't ask again should turn off confirmation")
      dock.setExtensionEnabled("trash", false)
      return true
    }},
    { name: "enable the Trash extension again", run: function() {
      if (dock.savingExtension || trash) return false
      dock.setExtensionEnabled("trash", true)
      return true
    }},
    { name: "restore the saved Trash preference", run: function() {
      if (!trash || !trash.confirmationSettingsReady || trash.itemCount !== 0) return false
      expect(!trash.confirmEmpty, "The saved preference should survive a reload")
      dock.extensions.invokeIcon(dock.extensions.model.get(0).iconKey, "dropFiles", [["file:///example/direct-empty"]])
      return true
    }},
    { name: "empty Trash directly after turning confirmation off", run: function() {
      if (!trash.canEmpty) return false
      extensionWindow.popup.openExtensionMenu(trashSlot())
      findControl(extensionWindow.popup.anchoredView, "text", "Empty Trash").clicked()
      expect(!extensionWindow.popup.anchoredView && !trash.confirmation.visible && trash.operation.running,
        "Empty Trash should start immediately when confirmation is off")
      return true
    }},
    { name: "refresh Trash state after emptying without confirmation", run: function() {
      if (trash.itemCount !== 0) return false
      dock.settingsPanel.open(extensionWindow.screen)
      var page = dock.settingsPanel.contentItem
      findAction(findControl(page, "label", "Trash"), "Settings for Trash").clicked()
      return true
    }},
    { name: "restore confirmation from the Trash settings page", run: function() {
      var toggle = findControl(dock.settingsPanel.contentItem, "label", "Confirm before emptying Trash")
      if (!toggle?.enabled) return false
      expect(!toggle.checked, "The settings switch should reflect Don't ask again")
      toggle.clicked()
      return true
    }},
    { name: "show confirmations again after re-enabling them", run: function() {
      if (trash.savingConfirmation) return false
      expect(trash.confirmEmpty, "The settings switch should turn confirmation back on")
      findControl(dock.settingsPanel.contentItem, "text", "Extensions").clicked()
      dock.settingsPanel.close()
      external.configured = [secondPath, { path: multiPath, settings: { names: ["Downloads", 1, "Projects"] } }]
      return true
    }},
    { name: "publish and dispatch multiple icons from manifest settings", run: function() {
      if (visibleIds(external) !== "example.second,example.second,example.multi,example.multi") return false
      var downloads = external.model.get(2).iconKey
      var projects = external.model.get(3).iconKey
      projectsKey = projects
      expect(downloads !== projects && external.iconFor(downloads).tooltip === "Downloads", "Each valid value should supply its own icon")
      expect(external.actionsFor(multi, external.iconFor(projects))[0].id === "open", "The second icon should offer its own actions")
      external.invokeIcon(downloads, "activate", [])
      expect(multi.event.join(",") === "activate,Downloads", "The click should reach Downloads")
      external.invokeIcon(projects, "triggerAction", ["open"])
      expect(multi.event.join(",") === "action,Projects,open", "The menu action should reach Projects")
      external.invokeIcon(projects, "dropFiles", [["file:///example/file"]])
      expect(multi.event.join(",") === "drop,Projects,file:///example/file", "The drop should reach Projects")
      external.configured = [{ path: multiPath, settings: { names: ["Projects", "Downloads"] } }, secondPath]
      return true
    }},
    { name: "retain icon identity on reorder and remove all icons on a live settings update", run: function() {
      if (!multi || multi.settings.names.join(",") !== "Projects,Downloads"
        || visibleIds(external) !== "example.multi,example.multi,example.second,example.second") return false
      var projects = external.model.get(0).iconKey
      expect(projects === projectsKey && external.iconFor(projects).tooltip === "Projects",
        "Projects should keep its identity when moved to the front")
      external.configured = [{ path: multiPath, settings: { names: ["Projects"] } }, secondPath]
      return true
    }},
    { name: "keep the same callback interface when a configurable extension shows one icon", run: function() {
      if (visibleIds(external) !== "example.multi,example.second,example.second") return false
      expect(multi && multi.event.join(",") === "drop,Projects,file:///example/file", "Changing settings should preserve the instance")
      expect(external.model.get(0).iconKey === projectsKey, "The remaining icon should retain its identity")
      external.invokeIcon(projectsKey, "activate", [])
      expect(multi.event.join(",") === "activate,Projects", "A one-item array still passes the icon ID")
      external.configured = [{ path: multiPath, settings: { names: ["Projects"], show: false } }, secondPath]
      return true
    }},
    { name: "keep a configurable extension active with zero icons", run: function() {
      if (visibleIds(external) !== "example.second,example.second") return false
      expect(multi && multi.event.join(",") === "activate,Projects", "An empty array should preserve the instance")
      external.invokeIcon(projectsKey, "triggerAction", ["open"])
      expect(multi.event.join(",") === "activate,Projects", "A removed icon should not receive events")
      var toggle = findControl(dock.settingsPanel.contentItem, "label", "Multi Example")
      expect(toggle && !toggle.checked, "The configured external extension should be listed while disabled")
      expect(findItem(dock.settingsPanel.contentItem, function(item) { return item.text === "Error: invalid default for invalid" }),
        "An invalid settings declaration should be reported in the panel")
      expect(!dock.extensions.instanceFor("example.invalid"), "An invalid declaration should prevent the entry point from running")
      toggle.clicked()
      return true
    }},
    { name: "edit external extension settings through the management panel", run: function() {
      var toggle = findControl(dock.settingsPanel.contentItem, "label", "Show icons")
      var instance = dock.extensions.instanceFor("example.multi")
      if (!instance || !toggle || dock.savingExtension) return false
      expect(toggle.checked && visibleIds(dock.extensions) === "trash,example.multi,example.multi",
        "An invalid saved boolean should use the default")
      var slot = findItem(extensionWindow, function(item) { return item.iconKey && item.displayName === "Second" })
      expect(slot, "Both extension icons should have their own visible delegates")
      extensionWindow.popup.openExtensionMenu(slot)
      expect(extensionWindow.popup.open, "The second icon should open its own context menu")
      expect(extensionWindow.popup.extensionActions.length === 1, "Actions that relied on host confirmation should be hidden")
      var previousEvent = instance.event
      extensionWindow.popup.chooseExtensionAction("discard")
      expect(instance.event === previousEvent, "An action that relied on host confirmation must never be dispatched")
      extensionWindow.popup.chooseExtensionAction("open")
      expect(instance.event.join(",") === "action,Second,open", "The Dock menu should act on its selected icon")
      extensionWindow.popup.openExtensionMenu(slot)
      toggle.clicked()
      return true
    }},
    { name: "edit a numeric setting after its icons are hidden", run: function() {
      if (dock.savingExtension || visibleIds(dock.extensions) !== "trash") return false
      expect(!extensionWindow.popup.open, "Removing an icon should close its open menu")
      var editor = findItem(dock.settingsPanel.contentItem, function(item) {
        return typeof item.accepted === "function" && item.Accessible.name === "Icon limit"
      })
      expect(editor && editor.text === "5", "The number editor should show its default")
      editor.text = "3oops"
      editor.accepted()
      expect(!dock.savingExtension, "Invalid numeric text should not be saved")
      editor.text = "1.5e1"
      editor.accepted()
      return true
    }},
    { name: "edit a choice defined by the extension", run: function() {
      var instance = dock.extensions.instanceFor("example.multi")
      if (dock.savingExtension || instance.settings.limit !== 15) return false
      var dropdown = findItem(dock.settingsPanel.contentItem, function(item) {
        return item.label === "Palette" && typeof item.changed === "function"
      })
      expect(dropdown && dropdown.value === "warm", "The choice should show its default")
      dropdown.value = "cool"
      dropdown.changed("cool")
      return true
    }},
    { name: "disable an external extension without clearing its parameters", run: function() {
      var instance = dock.extensions.instanceFor("example.multi")
      if (dock.savingExtension || instance.settings.palette !== "cool") return false
      var toggle = findControl(dock.settingsPanel.contentItem, "label", "Multi Example")
      expect(toggle.checked, "An enabled extension can have no icons")
      toggle.clicked()
      return true
    }},
    { name: "unload the external extension after disabling it", run: function() {
      if (dock.savingExtension || dock.extensions.instanceFor("example.multi")) return false
      var toggle = findControl(dock.settingsPanel.contentItem, "label", "Folders")
      expect(toggle && !toggle.checked, "Folders should be available as a built-in")
      dock.settingsPanel.open(Quickshell.screens[0])
      toggle.clicked()
      return true
    }},
    { name: "show no icons for an empty Folders extension and add the first directory", run: function() {
      if (!folders || dock.savingExtension) return false
      expect(visibleIds(dock.extensions) === "trash", "An empty directory list should have no icons")
      chooseDirectory(firstFolder)
      return true
    }},
    { name: "add a second directory with its own icon", run: function() {
      if (folderPaths() !== firstFolder || dock.savingExtension) return false
      chooseDirectory(secondFolder)
      return true
    }},
    { name: "reject a repeated directory and reorder folder icons from the panel", run: function() {
      if (folderPaths() !== [firstFolder, secondFolder].join("|") || dock.savingExtension) return false
      chooseDirectory(secondFolder)
      expect(!dock.savingExtension, "Adding an already configured directory should not write settings")
      var down = findControl(dock.settingsPanel.contentItem, "text", "Down")
      expect(down && down.enabled, "The first directory should be movable down")
      down.clicked()
      return true
    }},
    { name: "route file drops to the folder represented by the icon", run: function() {
      if (folderPaths() !== [secondFolder, firstFolder].join("|") || dock.savingExtension) return false
      var slot = folderSlot(firstFolder)
      expect(slot && slot.dropExtensionKey, "Folder icons should accept file drops")
      dock.extensions.invokeIcon(slot.dropExtensionKey, "dropFiles", [[
        Commons.Util.fileUrl(fixture + "/Folder alias/top-level.txt"),
        Commons.Util.fileUrl(fixture + "/top-level.txt"),
        Commons.Util.fileUrl(fixture + "/copy # 100%.txt"),
        Commons.Util.fileUrl(fixture + "/copy # 100%.txt")
      ]])
      return true
    }},
    { name: "show a folder menu with a top action, subdirectories and files", run: function() {
      if (folderPaths() !== [secondFolder, firstFolder].join("|") || dock.savingExtension) return false
      extensionWindow.popup.activateExtension(folderSlot(firstFolder))
      expect(extensionWindow.popup.open, "Left click should open the folder menu")
      expect(!findNamedObject(extensionWindow, "dockActionMenu").visible,
        "An anchored view should not show the Dock action menu")
      expect(extensionWindow.popup.anchoredView.menuActions[0].text === "Open Current Folder", "Open Current Folder belongs at the top")
      extensionWindow.popup.activateExtension(folderSlot(firstFolder))
      expect(!extensionWindow.popup.open, "Clicking the same folder again should close its menu")
      extensionWindow.popup.activateExtension(folderSlot(firstFolder))
      expect(extensionWindow.popup.open, "Clicking again should reopen the folder menu")
      extensionWindow.popup.handleOutsideClick()
      expect(!extensionWindow.popup.open, "Folders should close its view when the host forwards an outside click")
      extensionWindow.popup.activateExtension(folderSlot(firstFolder))
      return true
    }},
    { name: "replace the menu contents when entering a subdirectory", run: function() {
      var nested = folderAction("Nested # folder")
      if (!nested) return false
      expect(!browseControl("ScrollUp").visible && !browseControl("ScrollDown").visible,
        "A short list should show neither scroll indicator")
      expect(folderAction("top-level.txt"), "The root file should be present")
      extensionWindow.popup.anchoredView.activateAction(nested.id)
      expect(extensionWindow.popup.open, "Entering a subdirectory should keep the menu open")
      return true
    }},
    { name: "open a file from the subdirectory menu", run: function() {
      var file = folderAction("notes %20.txt")
      if (!file) return false
      expect(!folderAction("top-level.txt"), "The submenu should replace the parent contents")
      extensionWindow.popup.anchoredView.activateAction(file.id)
      expect(!extensionWindow.popup.open, "Opening a file should close the menu")
      extensionWindow.popup.activateExtension(folderSlot(firstFolder))
      return true
    }},
    { name: "browse into the subdirectory again", run: function() {
      var nested = folderAction("Nested # folder")
      if (!nested) return false
      extensionWindow.popup.anchoredView.activateAction(nested.id)
      return true
    }},
    { name: "return to the parent folder in the same menu", run: function() {
      if (!folderAction("notes %20.txt")) return false
      extensionWindow.popup.anchoredView.activateAction(folderAction("Back").id)
      expect(extensionWindow.popup.open, "Back should keep the menu open")
      return true
    }},
    { name: "enter a child again from the restored parent contents", run: function() {
      var nested = folderAction("Nested # folder")
      if (!nested) return false
      expect(!folderAction("Back") && !folderAction("notes %20.txt"), "The root menu should restore just the root contents")
      extensionWindow.popup.anchoredView.activateAction(nested.id)
      return true
    }},
    { name: "open the current subdirectory and use the context menu to open the configured root", run: function() {
      if (!folderAction("notes %20.txt")) return false
      extensionWindow.popup.anchoredView.activateAction(extensionWindow.popup.anchoredView.menuActions[0].id)
      expect(!extensionWindow.popup.open, "Opening the current folder should close the menu")
      extensionWindow.popup.openExtensionMenu(folderSlot(firstFolder))
      expect(extensionWindow.popup.anchoredView.menuActions.length === 1 && extensionWindow.popup.anchoredView.menuActions[0].text === "Open",
        "The right-click menu should have one Open action")
      extensionWindow.popup.anchoredView.activateAction(extensionWindow.popup.anchoredView.menuActions[0].id)
      dock.setExtensionSetting("folders", "directories", [missingFolder, secondFolder, firstFolder])
      return true
    }},
    { name: "open the browser for an unavailable folder", run: function() {
      if (folderPaths() !== [missingFolder, secondFolder, firstFolder].join("|") || dock.savingExtension) return false
      extensionWindow.popup.activateExtension(folderSlot(missingFolder))
      return true
    }},
    { name: "show a read error and preserve the unavailable folder until removed", run: function() {
      var error = folderAction("Could not read this folder.")
      if (!error) return false
      expect(error.enabled === false && extensionWindow.popup.anchoredView.menuActions[0].id === "open", "Keep Open visible during listing errors")
      extensionWindow.popup.openExtensionMenu(folderSlot(missingFolder))
      extensionWindow.popup.anchoredView.activateAction("open")
      var field = findItem(dock.settingsPanel.contentItem, function(item) { return item.field && item.field.key === "directories" && typeof item.removeItem === "function" })
      var remove = findControl(field, "text", "Remove")
      expect(remove, "The directory list should offer removal")
      remove.clicked()
      return true
    }},
    { name: "persist the remaining folders in display order", run: function() {
      if (dock.savingExtension || folderPaths() !== [secondFolder, firstFolder].join("|")) return false
      dock.preferences.setPosition("bottom")
      return true
    }},
    { name: "open a long folder list on a horizontal dock", run: function() {
      if (extensionWindow.position !== "bottom") return false
      extensionWindow.popup.activateExtension(folderSlot(secondFolder))
      return true
    }},
    { name: "show more than six rows and hint when there is content below", run: function() {
      var viewport = browseControl("Viewport")
      if (viewport.count !== 60) return false
      expect(viewport.height > extensionWindow.popupRoom, "A long list should have more height than a standard menu")
      expect(!browseControl("ScrollUp").visible && browseControl("ScrollDown").visible,
        "Only the down indicator should appear at the top")
      var start = viewport.contentY
      browseControl("ScrollDown").scroll()
      expect(viewport.contentY > start, "The down control should move the list down")
      return true
    }},
    { name: "show both scroll indicators in the middle of the folder", run: function() {
      expect(browseControl("ScrollUp").visible && browseControl("ScrollDown").visible,
        "Both indicators should appear when there is content above and below")
      var viewport = browseControl("Viewport")
      var start = viewport.contentY
      browseControl("ScrollUp").scroll()
      expect(viewport.atYBeginning && viewport.contentY < start, "The up control should move back to the top")
      var down = browseControl("ScrollDown")
      var pointer = findItem(down, function(item) { return typeof item.pressAndHold === "function" })
      pointer.pressAndHold(null)
      return true
    }},
    { name: "repeat scrolling while an indicator is held", run: function() {
      var viewport = browseControl("Viewport")
      if (viewport.atYBeginning) return false
      var down = browseControl("ScrollDown")
      var pointer = findItem(down, function(item) { return typeof item.pressAndHold === "function" })
      pointer.released(null)
      expect(!down.held, "Releasing the indicator should stop the repeat timer")
      for (var i = 0; i < viewport.count; i++) browseControl("ScrollDown").scroll()
      return true
    }},
    { name: "show only the up indicator at the bottom of the folder", run: function() {
      expect(browseControl("ScrollUp").visible && !browseControl("ScrollDown").visible,
        "Only the up indicator should appear at the bottom")
      extensionWindow.popup.close()
      dock.preferences.setPosition("right")
      return true
    }},
    { name: "restore the original test dock position", run: function() {
      if (extensionWindow.position !== "right") return false
      external.configured = [{ path: fixture + "/Empty settings", settings: { unknown: true } }]
      return true
    }},
    { name: "supply an empty settings object for an explicit empty declaration", run: function() {
      return visibleIds(external) === "example.empty-settings"
    }},
    { name: "mount a custom icon component with its data", run: function() {
      customRenderer.icon = { iconComponent: testIcon, value: "First" }
      expect(customRenderer.view && customRenderer.view.value === "First", "Required icon data must be supplied at creation")
      originalHelloView = customRenderer.view
      customRenderer.icon = { iconComponent: testIcon, value: "Updated" }
      customRenderer.width = 48
      return true
    }},
    { name: "update custom icon data and size without recreating its view", run: function() {
      expect(customRenderer.view === originalHelloView && customRenderer.view.value === "Updated",
        "The same component must retain its view and receive reactive icon data")
      expect(customRenderer.view.width === 48 && customRenderer.view.height === 32, "View size follows its host")
      customRenderer.icon = { iconComponent: invalidIcon }
      expect(!customRenderer.view, "A nonvisual component must not be mounted")
      customRenderer.icon = { iconComponent: "not a component" }
      expect(!customRenderer.view, "An invalid component reference must not be mounted")
      customRenderer.icon = null
      originalHelloView = null
      return true
    }},
    { name: "reject a directory without a manifest", run: function() {
      importDirectory(firstFolder)
      return true
    }},
    { name: "reject malformed JSON", run: function() {
      if (dock.savingExtension || !dock.extensionSaveError) return false
      expect(!dock.extensions.sourceFor(firstFolder), "Invalid imports must not be saved")
      importDirectory(fixture + "/Bad JSON")
      return true
    }},
    { name: "reject a missing QML entry point", run: function() {
      if (dock.savingExtension || !dock.extensionSaveError) return false
      importDirectory(fixture + "/Missing entry")
      return true
    }},
    { name: "reject entry point traversal", run: function() {
      if (dock.savingExtension || !dock.extensionSaveError) return false
      importDirectory(fixture + "/Traversal")
      return true
    }},
    { name: "reject reserved IDs", run: function() {
      if (dock.savingExtension || !dock.extensionSaveError) return false
      importDirectory(fixture + "/Reserved")
      return true
    }},
    { name: "finish rejecting invalid manifests", run: function() {
      if (dock.savingExtension || !dock.extensionSaveError) return false
      importDirectory(fixture + "/Bad settings import")
      return true
    }},
    { name: "reject invalid settings before adding the hello example", run: function() {
      if (dock.savingExtension || !dock.extensionSaveError) return false
      expect(!dock.extensions.sourceFor(fixture + "/Bad settings import"), "Invalid settings must not be imported")
      importDirectory(helloPath)
      return true
    }},
    { name: "import and enable the uninstalled hello example", run: function() {
      if (dock.savingExtension || !hello) return false
      expect(!dock.extensionSaveError && hello.icons.length === 0, "A valid import starts with default settings")
      expect(dock.extensions.settingsSources.some(function(source) { return source.reference === helloPath }),
        "External extensions belong in the same settings list")
      importDirectory(helloPath + "/")
      return true
    }},
    { name: "reject the same directory twice", run: function() {
      if (dock.savingExtension || !dock.extensionSaveError) return false
      expect(dock.extensions.entries.filter(function(entry) { return entry.reference === helloPath }).length === 1,
        "Import must not duplicate the path")
      importDirectory(fixture + "/Duplicate hello")
      return true
    }},
    { name: "reject a duplicate ID even from another directory", run: function() {
      if (dock.savingExtension || !dock.extensionSaveError) return false
      expect(!dock.extensions.sourceFor(fixture + "/Duplicate hello"), "Duplicate IDs must not be saved")
      dock.setExtensionSetting(helloPath, "names", ["Alice", "张三", "Alice", "<img>", "😀 Smile", "  "])
      return true
    }},
    { name: "render a text icon for each nonblank name", run: function() {
      if (dock.savingExtension || hello.icons.length !== 5) return false
      expect(hello.icons.every(function(icon) { return icon.iconComponent instanceof Component }),
        "The extension supplies its own rendering component")
      var initials = hello.icons.map(function(icon) {
        var slot = findItem(extensionWindow, function(item) { return item.iconKey === JSON.stringify(["helloext", icon.id]) })
        var initial = slot && findNamedObject(slot, "helloInitial")
        return initial ? initial.text : "missing"
      })
      expect(initials.join("|") === "A|张|A|<|😀", "Extension-rendered icons use the first Unicode character")
      expect(new Set(hello.icons.map(function(icon) { return icon.id })).size === 5, "Duplicate names need distinct icon IDs")
      var slot = findItem(extensionWindow, function(item) { return item.iconKey && item.displayName === "<img>" })
      var host = slot && findNamedObject(slot, "dockExtensionIcon")
      expect(host && host.view && host.view.width === extensionWindow.iconSize && host.view.height === extensionWindow.iconSize,
        "The Dock sizes the extension-owned visual")
      expect(!host.enabled && host.clip && slot.mouse.cursorShape === Qt.ArrowCursor,
        "The Dock retains pointer handling and clips custom visuals to the icon area")
      extensionWindow.popup.activateExtension(slot)
      return true
    }},
    { name: "show a plain text greeting and close it", run: function() {
      var greeting = findNamedObject(extensionWindow, "helloGreeting")
      if (!greeting) return false
      expect(greeting.text === "Hello <img>" && greeting.textFormat === Text.PlainText, "Names must stay plain text")
      var close = findControl(extensionWindow, "text", "Close")
      expect(close, "The greeting needs a close button")
      close.clicked()
      expect(!extensionWindow.popup.anchoredView, "Close should dismiss the greeting")
      var slot = findItem(extensionWindow, function(item) { return item.iconKey && item.displayName === "<img>" })
      originalHelloView = findNamedObject(slot, "dockExtensionIcon").view
      secondDock = additionalDock.createObject(testWindow.contentItem)
      dock.setExtensionSetting(helloPath, "names", ["😀 Smile", "<img>", "Alice", "张三", "Alice", "  "])
      return true
    }},
    { name: "preserve custom visuals on reorder and create separate visuals for each Dock", run: function() {
      if (dock.savingExtension || hello.icons[0].tooltip !== "😀 Smile") return false
      var slot = findItem(extensionWindow, function(item) { return item.iconKey && item.displayName === "<img>" })
      var other = findItem(secondDock, function(item) { return item.iconKey === slot.iconKey })
      if (!other) return false
      var view = findNamedObject(slot, "dockExtensionIcon").view
      var otherView = findNamedObject(other, "dockExtensionIcon").view
      expect(view === originalHelloView, "Reordering should preserve a custom visual with the same icon ID")
      expect(otherView && otherView !== view && otherView.icon === view.icon,
        "Each Dock creates its own visual from shared extension data")
      secondDock.destroy()
      secondDock = null
      originalHelloView = null
      dock.setExtensionEnabled(helloPath, false)
      return true
    }},
    { name: "disable an external extension and retain its names", run: function() {
      if (dock.savingExtension || hello) return false
      expect(!findNamedObject(extensionWindow, "helloInitial"), "Disabling must destroy the extension's visual instances")
      expect(dock.extensions.sourceFor(helloPath).resolved.values.names.length === 6, "Disabling must retain settings")
      dock.setExtensionEnabled(helloPath, true)
      return true
    }},
    { name: "restore the example and remove it through its settings control", run: function() {
      if (dock.savingExtension || !hello || hello.icons.length !== 5) return false
      var toggle = findControl(dock.settingsPanel.contentItem, "label", "Hello Extension")
      expect(toggle, "The external extension must have a standard enable switch")
      var remove = findAction(toggle, "Remove Hello Extension")
      expect(remove && remove.visible, "External extensions must offer Remove")
      remove.clicked()
      return true
    }},
    { name: "unload and forget the removed extension", run: function() {
      if (dock.savingExtension || hello || dock.extensions.sourceFor(helloPath)) return false
      expect(!dock.extensions.entries.some(function(entry) { return entry.reference === helloPath }),
        "Removal must drop the saved entry and its settings")
      importDirectory(fixture + "/Legacy menu")
      return true
    }},
    { name: "exercise legacy createMenu sessions and keep open on true", run: function() {
      var legacy = dock.extensions.instanceFor("example.legacy-menu")
      if (dock.savingExtension || !legacy) return false
      var slot = findItem(extensionWindow, function(item) { return item.extensionId === "example.legacy-menu" })
      if (!slot) return false
      extensionWindow.popup.activateExtension(slot)
      expect(extensionWindow.popup.open && extensionWindow.popup.extensionActions.length === 2
        && extensionWindow.popup.extensionActions[0].text === "Step 0",
        "Legacy createMenu should populate the browse menu on left click")
      extensionWindow.popup.chooseExtensionAction("stay")
      expect(extensionWindow.popup.open && extensionWindow.popup.extensionActions[0].text === "Step 1",
        "Returning true from a legacy menu action should keep the session open")
      extensionWindow.popup.chooseExtensionAction("finish")
      expect(!extensionWindow.popup.open && legacy.finished === 1,
        "Returning false from a legacy menu action should close the menu")
      return true
    }},
    { name: "destroy finished legacy createMenu sessions and toggle off on second click", run: function() {
      var legacy = dock.extensions.instanceFor("example.legacy-menu")
      if (!legacy || legacy.destroyedSessions !== 1) return false
      var slot = findItem(extensionWindow, function(item) { return item.extensionId === "example.legacy-menu" })
      extensionWindow.popup.activateExtension(slot)
      expect(extensionWindow.popup.open, "Clicking again should open a fresh legacy menu session")
      extensionWindow.popup.activateExtension(slot)
      expect(!extensionWindow.popup.open, "Clicking the active legacy icon again should toggle its menu off")
      dock.removeExternalExtension(fixture + "/Legacy menu")
      return true
    }},
    { name: "remove the temporary legacy menu fixture before continuing", run: function() {
      return !dock.savingExtension && !dock.extensions.instanceFor("example.legacy-menu")
        && !dock.extensions.sourceFor(fixture + "/Legacy menu")
    }},
    { name: "look up and pin app IDs matching object properties", run: function() {
      expect(dock.itemFor("constructor") === null, "A missing app ID must return null")
      dock.pinAt("__proto__", 0)
      expect(dock.pinnedKeys.join(",") === "__proto__,example", "Pinning must retain the new ID and the hidden pin")
      return true
    }},
    { name: "save the updated pins to Shell settings", run: function() {
      return JSON.parse(shellFixtureSettings.text()).dock.pinned.join(",") === "__proto__,example"
    }},
    { name: "start the app drop check without exposing drag data in process arguments", run: function() {
      fileDrop.startAppDropCheck([Commons.Util.fileUrl(fixture + "/résumé # notes.txt")])
      expect(fileDrop.check.command.length === 2, "The helper command must contain only the interpreter and script")
      return true
    }},
    { name: "read compatible apps and canonical URIs from the probe", run: function() {
      if (!fileDrop.result) return false
      expect(fileDrop.result.appIds.join(",") === "dogedock-test-text", "Only the compatible app should match")
      expect(decodeURIComponent(fileDrop.result.uris.join(",")) === "file://" + fixture + "/résumé # notes.txt",
        "The probe must return the complete file URI")
      fileDrop.reset()
      return true
    }},
    { name: "enable the built-in wallpaper extension from its disabled list row", run: function() {
      var content = dock.settingsPanel.contentItem
      var toggle = findControl(content, "label", "Wallpaper")
      expect(toggle && !toggle.checked && !wallpaper, "Wallpaper should be opt-in")
      expect(!findControl(content, "text", "Wallpaper"), "Disabled extensions should have no sidebar entry")
      var settings = findAction(toggle, "Settings for Wallpaper")
      expect(settings && !settings.enabled, "The list jump should be available when enabled")
      toggle.clicked()
      return true
    }},
    { name: "enable the wallpaper icon before choosing an image", run: function() {
      if (!wallpaper || !wallpaper.ready || dock.savingExtension) return false
      var content = dock.settingsPanel.contentItem
      expect(findControl(content, "text", "Wallpaper"), "Enabled extensions should have a sidebar entry")
      var settings = findAction(findControl(content, "label", "Wallpaper"), "Settings for Wallpaper")
      settings.clicked()
      var page = findItem(content, function(item) { return item.wallpaper === wallpaper })
      expect(page, "The settings button should load a page bound to the running extension")
      var picker = findNamedObject(content, "wallpaperImagePicker")
      expect(picker && page.pathFromUrl(Commons.Util.fileUrl(secondImage)) === secondImage,
        "The picker should preserve special characters in a local path")
      var toggle = findNamedObject(content, "showDockIcon")
      expect(toggle && !toggle.checked && !wallpaperSlot(), "Wallpaper should default to no Dock icon")
      toggle.toggled()
      return true
    }},
    { name: "use the terracotta roll when no system wallpaper is available", run: function() {
      var slot = wallpaperSlot()
      if (wallpaper.busy || !slot) return false
      expect(String(slot.iconSource).endsWith("/icons/wallpaper.svg") && !slot.icon.iconComponent,
        "An empty wallpaper should use the bundled fixed icon")
      var toggle = findNamedObject(dock.settingsPanel.contentItem, "showWallpaperPreview")
      expect(toggle.visible && toggle.checked, "Preview should default to on")
      toggle.toggled()
      return true
    }},
    { name: "apply an image with the Dock preview turned off", run: function() {
      if (wallpaper.busy || wallpaper.config.showWallpaperPreview) return false
      var content = dock.settingsPanel.contentItem
      var page = findItem(content, function(item) { return item.wallpaper === wallpaper })
      page.image = secondImage
      findControl(content, "text", "Apply").clicked()
      return true
    }},
    { name: "switch from the fixed icon to the preview without reapplying the image", run: function() {
      if (wallpaper.busy) return false
      expect(wallpaper.lastPath === secondImage && !wallpaper.rotation.running, "Single mode should apply once")
      expect(!wallpaperSlot().icon.iconComponent, "The fixed icon should not load a wallpaper thumbnail")
      findNamedObject(dock.settingsPanel.contentItem, "showWallpaperPreview").toggled()
      return true
    }},
    { name: "open the same single-image menu with either mouse button", run: function() {
      var slot = wallpaperSlot()
      if (wallpaper.busy || !slot) return false
      var artwork = findNamedObject(slot, "wallpaperIconArtwork")
      var preview = findNamedObject(slot, "wallpaperIconPreview")
      if (wallpaper.currentWallpaperPath !== secondImage
        || !artwork || artwork.status !== Image.Ready
        || !preview || !preview.visible || preview.status !== Image.Ready) return false
      expect(wallpaper.pathFromUrl(preview.source) === secondImage,
        "The Dock icon preview should render the active system wallpaper")
      expect(preview.width >= extensionWindow.iconSize * 0.95 && preview.height >= extensionWindow.iconSize * 0.85
        && String(artwork.source).endsWith("/icons/paper-curl.svg") && artwork.height <= extensionWindow.iconSize * 0.21,
        "The wallpaper should fill the paper face above the rolled edge")
      extensionWindow.popup.activateExtension(slot)
      var left = extensionWindow.popup.anchoredView.menuActions.map(function(action) { return action.id }).join(",")
      extensionWindow.popup.close()
      extensionWindow.popup.openExtensionMenu(slot)
      var right = extensionWindow.popup.anchoredView.menuActions.map(function(action) { return action.id }).join(",")
      expect(left === "image,export,settings" && right === left, "Both clicks should open the same single-image menu")
      dock.settingsPanel.close()
      dock.settingsPanel.selectedKey = "general"
      extensionWindow.popup.anchoredView.activateAction("settings")
      expect(!extensionWindow.popup.anchoredView, "The menu Settings action should close the menu")
      return true
    }},
    { name: "open the Wallpaper settings from the menu", run: function() {
      if (!dock.settingsPanel.visible) return false
      expect(dock.settingsPanel.selectedKey === "extension:wallpaper",
        "The menu Settings action should open the Wallpaper page")
      extensionWindow.popup.openExtensionMenu(wallpaperSlot())
      extensionWindow.popup.anchoredView.activateAction("image")
      var picker = findNamedObject(extensionWindow.popup.anchoredView, "wallpaperMenuImagePicker")
      expect(picker && picker.visible, "Change wallpaper should show the image picker")
      picker.selectedFile = Commons.Util.fileUrl(menuImage)
      picker.accepted()
      return true
    }},
    { name: "drop the first supported image onto the single wallpaper icon", run: function() {
      var slot = wallpaperSlot()
      var preview = slot ? findNamedObject(slot, "wallpaperIconPreview") : null
      if (wallpaper.busy || wallpaper.currentWallpaperPath !== menuImage
        || !preview || preview.status !== Image.Ready
        || wallpaper.pathFromUrl(preview.source) !== menuImage) return false
      expect(wallpaper.lastPath === menuImage, "The Dock picker should apply the selected image")
      dropOnWallpaper([wallpaperDirectory + "/0 fake.png", droppedImage, firstImage])
      return true
    }},
    { name: "open Wallpaper from the sidebar and start rotation with the first image", run: function() {
      if (wallpaper.busy) return false
      expect(wallpaper.lastPath === droppedImage && wallpaper.config.image === droppedImage && !wallpaper.rotation.running,
        "The first supported dropped file should become the saved single image")
      var content = dock.settingsPanel.contentItem
      findControl(content, "text", "Extensions").clicked()
      expect(!findNamedObject(content, "wallpaperImagePicker"), "Leaving a page should unload its view")
      findControl(content, "text", "Wallpaper").clicked()
      var page = findItem(content, function(item) { return item.wallpaper === wallpaper })
      expect(page && page.image === droppedImage, "The settings page should show the saved single image")
      findControl(content, "text", "Directory rotation").clicked()
      page.directory = wallpaperDirectory
      expect(!findControl(content, "text", "Previous").enabled && !findControl(content, "text", "Next").enabled,
        "Navigation should wait until the selected directory is applied")
      findControl(content, "text", "Apply").clicked()
      return true
    }},
    { name: "step backward from the first image and pause the timer during the switch", run: function() {
      if (wallpaper.busy) return false
      expect(wallpaper.lastPath === firstImage && wallpaper.rotation.running, "Directory mode should apply the first image and start the timer")
      var previous = findControl(dock.settingsPanel.contentItem, "text", "Previous")
      expect(previous.enabled, "Previous should be available for the applied directory")
      previous.clicked()
      expect(wallpaper.busy && !wallpaper.rotation.running, "A manual switch should stop the pending countdown")
      return true
    }},
    { name: "step forward from the last image after the timer restarts", run: function() {
      if (wallpaper.busy) return false
      expect(wallpaper.lastPath === thirdImage && wallpaper.rotation.running, "Previous should wrap to the last image and restart the timer")
      findControl(dock.settingsPanel.contentItem, "text", "Next").clicked()
      expect(wallpaper.busy && !wallpaper.rotation.running, "Next should also stop the pending countdown")
      return true
    }},
    { name: "rotate while the settings window is closed", run: function() {
      if (wallpaper.busy) return false
      expect(wallpaper.lastPath === firstImage && wallpaper.rotation.running, "Next should wrap to the first image and restart the timer")
      dock.settingsPanel.close()
      expect(!findNamedObject(dock.settingsPanel.contentItem, "wallpaperDirectoryPicker"), "Closing settings should unload the view")
      wallpaper.rotation.triggered()
      return true
    }},
    { name: "disable rotation and return to the Extensions page", run: function() {
      if (wallpaper.busy) return false
      expect(wallpaper.lastPath === secondImage, "The next timer tick should use the next image")
      dock.settingsPanel.open(Quickshell.screens[0])
      dock.setExtensionEnabled("wallpaper", false)
      return true
    }},
    { name: "remove the disabled extension's page and sidebar item", run: function() {
      if (wallpaper || dock.savingExtension) return false
      var content = dock.settingsPanel.contentItem
      expect(dock.settingsPanel.selectedKey === "extensions", "Disabling a selected extension should return to Extensions")
      expect(!findControl(content, "text", "Wallpaper") && !findNamedObject(content, "wallpaperDirectoryPicker"),
        "A disabled extension should have no mounted settings page")
      dock.setExtensionEnabled("wallpaper", true)
      return true
    }},
    { name: "resume the wallpaper timer from saved settings", run: function() {
      if (!wallpaper || !wallpaper.ready || dock.savingExtension) return false
      expect(wallpaper.config.directory === wallpaperDirectory && wallpaper.rotation.running && !wallpaper.busy && !wallpaper.lastPath,
        "Restarting the extension should restore settings and wait for its interval")
      expect(wallpaperSlot(), "The Dock icon should be restored with the extension")
      var content = dock.settingsPanel.contentItem
      findControl(content, "text", "Wallpaper").clicked()
      var order = findNamedObject(content, "wallpaperRotationOrder")
      expect(order && order.value === "filename", "Rotation should default to filename order")
      order.changed("random")
      findControl(content, "text", "Apply").clicked()
      return true
    }},
    { name: "save random order without applying the unchanged directory", run: function() {
      if (wallpaper.busy) return false
      expect(wallpaper.config.order === "random" && !wallpaper.lastPath && wallpaper.rotation.running,
        "Saving the order should keep the current wallpaper and resume the timer")
      wallpaper.rotation.triggered()
      return true
    }},
    { name: "use random order on a rotation tick", run: function() {
      if (wallpaper.busy) return false
      expect(wallpaper.lastPath === firstImage || wallpaper.lastPath === thirdImage, "A random tick should skip the current image")
      extensionWindow.popup.openExtensionMenu(wallpaperSlot())
      var menu = extensionWindow.popup.anchoredView
      expect(menu.menuActions.map(function(action) { return action.id }).join(",") === "previous,next,directory,open,filename,random,export,settings"
        && menu.menuActions[5].checked, "Directory mode should offer navigation and both orders, marking the current one")
      menu.activateAction("filename")
      return true
    }},
    { name: "switch to the next wallpaper from the Dock menu", run: function() {
      if (wallpaper.busy) return false
      menuStepStart = wallpaper.lastPath
      extensionWindow.popup.activateExtension(wallpaperSlot())
      var menu = extensionWindow.popup.anchoredView
      expect(menu.menuActions[0].enabled && menu.menuActions[1].enabled, "Previous and Next should be available for the applied directory")
      var navigation = findNamedObject(menu, "wallpaperMenuNavigation")
      var previousButton = findControl(navigation, "text", "Previous")
      var nextButton = findControl(navigation, "text", "Next")
      if (navigation) navigation.forceLayout()
      expect(navigation && navigation.visible && previousButton && nextButton
        && previousButton.iconText === "\uf053" && nextButton.iconText === "\uf054"
        && previousButton.y === nextButton.y && previousButton.x < nextButton.x
        && menu.listActions.length === menu.menuActions.length - 2,
        "Previous and Next should share one menu row with left and right arrows")
      nextButton.clicked()
      expect(wallpaper.busy && !wallpaper.rotation.running && extensionWindow.popup.anchoredView === menu,
        "Next should pause the countdown and keep the menu open")
      expect(!menu.menuActions[0].enabled && !menu.menuActions[1].enabled, "Navigation should wait for the current switch")
      return true
    }},
    { name: "switch back to the previous wallpaper from the Dock menu", run: function() {
      if (wallpaper.busy) return false
      expect(wallpaper.lastPath && wallpaper.lastPath !== menuStepStart && wallpaper.rotation.running,
        "Next should apply a different image and restart the timer")
      extensionWindow.popup.anchoredView.activateAction("previous")
      return true
    }},
    { name: "close the menu after Dock navigation", run: function() {
      if (wallpaper.busy) return false
      expect(wallpaper.lastPath === menuStepStart && wallpaper.rotation.running, "Previous should return to the earlier image")
      extensionWindow.popup.anchoredView.dismiss()
      return true
    }},
    { name: "open the applied directory and pick a different directory from the Dock", run: function() {
      if (wallpaper.busy) return false
      var order = findNamedObject(dock.settingsPanel.contentItem, "wallpaperRotationOrder")
      expect(order.value === "filename" && wallpaper.rotation.running, "The menu order should synchronize to settings")
      extensionWindow.popup.activateExtension(wallpaperSlot())
      extensionWindow.popup.anchoredView.activateAction("open")
      extensionWindow.popup.activateExtension(wallpaperSlot())
      extensionWindow.popup.anchoredView.activateAction("directory")
      var picker = findNamedObject(extensionWindow.popup.anchoredView, "wallpaperMenuDirectoryPicker")
      expect(picker && picker.visible, "Change directory should show the folder picker")
      picker.selectedFolder = Commons.Util.fileUrl(menuDirectory)
      picker.accepted()
      return true
    }},
    { name: "start Save As for the current background", run: function() {
      if (wallpaper.busy || wallpaper.menuBusy) return false
      expect(wallpaper.lastPath === menuDirectory + "/Current.PNG", "The new directory should apply its first image")
      extensionWindow.popup.activateExtension(wallpaperSlot())
      extensionWindow.popup.anchoredView.activateAction("export")
      return true
    }},
    { name: "save the current wallpaper to the chosen file", run: function() {
      var picker = findNamedObject(extensionWindow.popup.anchoredView, "wallpaperMenuSavePicker")
      if (!picker.visible) return false
      expect(picker.sourcePath === wallpaper.lastPath && picker.defaultSuffix === "PNG", "Save As should use the actual wallpaper and suggest its extension")
      picker.selectedFile = Commons.Util.fileUrl(fixture + "/Saved # wallpaper.PNG")
      picker.accepted()
      return true
    }},
    { name: "drop images into the rotation directory without replacing the current wallpaper", run: function() {
      if (wallpaper.menuBusy) return false
      dropOnWallpaper([droppedImage, fixture + "/Duplicate/Current.PNG", wallpaperDirectory + "/0 fake.png"])
      return true
    }},
    { name: "hide the Dock icon while leaving wallpaper rotation active", run: function() {
      if (wallpaper.busy) return false
      expect(wallpaper.lastPath === menuDirectory + "/Current.PNG" && wallpaper.rotation.running,
        "Copying dropped images should leave the wallpaper and countdown active")
      expect(wallpaper.error.length > 0, "Invalid images and name collisions should be reported")
      findNamedObject(dock.settingsPanel.contentItem, "showWallpaperPreview").toggled()
      return true
    }},
    { name: "keep rotation active with the fixed icon and hide it", run: function() {
      if (wallpaper.busy || wallpaperSlot().icon.iconComponent) return false
      expect(wallpaper.rotation.running, "Turning off the preview should leave rotation active")
      findNamedObject(dock.settingsPanel.contentItem, "showDockIcon").toggled()
      return true
    }},
    { name: "remove the wallpaper extension after saving the hidden icon preference", run: function() {
      if (wallpaper.busy || wallpaperSlot()) return false
      expect(wallpaper.rotation.running && !wallpaper.config.showDockIcon, "Hiding the icon should leave rotation active")
      dock.setExtensionEnabled("wallpaper", false)
      return true
    }},
    { name: "enable Super Switcher as a built-in settings-only extension", run: function() {
      if (wallpaper || dock.savingExtension) return false
      var content = dock.settingsPanel.contentItem
      var toggle = findControl(content, "label", "Super Switcher")
      expect(toggle && !toggle.checked && !superSwitcher, "Super Switcher should be opt-in")
      expect(!findControl(content, "text", "Super Switcher"), "The disabled extension should have no sidebar entry")
      toggle.clicked()
      return true
    }},
    { name: "open the Super Switcher page from the Extensions list", run: function() {
      if (!superSwitcher || dock.savingExtension) return false
      var content = dock.settingsPanel.contentItem
      expect(findControl(content, "text", "Super Switcher"), "Enabling the extension should add a sidebar entry")
      expect(superSwitcher.icons.length === 0, "Super Switcher should publish no Dock icons")
      findAction(findControl(content, "label", "Super Switcher"), "Settings for Super Switcher").clicked()
      return true
    }},
    { name: "show only installation help when Super Switcher is absent", run: function() {
      var content = dock.settingsPanel.contentItem
      if (!findItem(content, function(item) { return item.text === "Super Switcher is not installed." })) return false
      expect(findItem(content, function(item) {
        return item.text === "omarchy plugin add https://github.com/harryxu/omarchy-super-switcher.git --enable"
      }), "The page should show Super Switcher's official installation command")
      expect(!findNamedObject(content, "super-switcher-background-mode"), "The page should omit settings when absent")
      expect(!findNamedObject(content, "super-switcher-border-width"), "The page should omit outline settings when absent")
      expect(findNamedObject(content, "super-switcher-project-link")?.visible,
        "The installation help should link to the Super Switcher project")
      dock.settingsPanel.selectedKey = "extensions"
      installedPlugins.setText("Invalid response")
      dock.settingsPanel.selectedKey = "extension:super-switcher"
      return true
    }},
    { name: "retry a failed installation check", run: function() {
      var retry = findControl(dock.settingsPanel.contentItem, "text", "Retry")
      if (!retry || !retry.visible) return false
      installedPlugins.setText(JSON.stringify([{ id: "harryxu.super-switcher", enabled: false }]))
      retry.clicked()
      return true
    }},
    { name: "edit all settings with Super Switcher installed but disabled", run: function() {
      var content = dock.settingsPanel.contentItem
      var background = findNamedObject(content, "super-switcher-background-mode")
      var outline = findNamedObject(content, "super-switcher-border-width")
      var preview = findNamedObject(content, "super-switcher-preview-mode")
      var modifiers = findNamedObject(content, "super-switcher-modifiers")
      if (!background?.enabled || !outline?.enabled || !preview?.enabled || !modifiers?.enabled) return false
      expect(findItem(content, function(item) { return item.visible && item.text?.startsWith("Super Switcher is disabled.") }),
        "The page should distinguish disabled and absent plugins")
      expect(background.value === "system" && preview.value === "static" && modifiers.value === "alt super",
        "Expected default background and preview plus the legacy modifier alias, got "
          + [background.value, preview.value, modifiers.value].join(", "))
      expect(outline.value === -1 && outline.widthText === "Default"
        && outline.minimum === -1 && outline.maximum === 6 && outline.integer && outline.tickCount === 8,
        "The outline setting should start at Default and offer the full pixel range")
      background.changed("translucent")
      outline.adjust(outline.step)
      preview.changed("live")
      modifiers.changed("super alt")
      return true
    }},
    { name: "confirm the file watcher sees a setting created by the extension", run: function() {
      if (switcherBackground.value !== "translucent" || switcherOutline.value !== "0") return false
      var content = dock.settingsPanel.contentItem
      if (findNamedObject(content, "super-switcher-preview-mode").value !== "live"
          || findNamedObject(content, "super-switcher-modifiers").value !== "super alt") return false
      dock.settingsPanel.close()
      installedPlugins.setText(JSON.stringify([{ id: "harryxu.super-switcher", enabled: true }]))
      dock.settingsPanel.open(Quickshell.screens[0])
      return true
    }},
    { name: "read the saved Super Switcher settings each time the page opens", run: function() {
      var content = dock.settingsPanel.contentItem
      var background = findNamedObject(content, "super-switcher-background-mode")
      var outline = findNamedObject(content, "super-switcher-border-width")
      var preview = findNamedObject(content, "super-switcher-preview-mode")
      var modifiers = findNamedObject(content, "super-switcher-modifiers")
      if (!background?.enabled || !outline?.enabled || !preview?.enabled || !modifiers?.enabled) return false
      expect(background.value === "translucent" && preview.value === "live" && modifiers.value === "super alt",
        "The installed extension should display its saved values")
      expect(outline.value === 0 && outline.widthText === "0 px", "A saved zero should reopen as zero instead of Default")
      expect(!findItem(content, function(item) { return item.visible && item.text?.startsWith("Super Switcher is disabled.") }),
        "An enabled Super Switcher should show its controls without the disabled message")
      expect(findNamedObject(content, "super-switcher-project-link")?.visible,
        "The settings page should link to the Super Switcher project")
      outline.dragging = true
      outline.liveValue = 6
      outline.moved(6)
      return true
    }},
    { name: "show the dragged outline width and save it on release", run: function() {
      var outline = findNamedObject(dock.settingsPanel.contentItem, "super-switcher-border-width")
      expect(outline.widthText === "6 px" && outline.value === 0 && switcherOutline.value === "0",
        "Dragging should update the readout and preserve the saved width until release")
      outline.dragging = false
      outline.released(6)
      return true
    }},
    { name: "save the maximum Super Switcher outline width and restore the default", run: function() {
      var outline = findNamedObject(dock.settingsPanel.contentItem, "super-switcher-border-width")
      if (switcherOutline.value !== "6" || !outline.enabled) return false
      expect(outline.value === 6 && outline.widthText === "6 px", "The outline slider should show the saved width")
      outline.released(outline.minimum)
      return true
    }},
    { name: "return to the automatic outline width after removing the override", run: function() {
      var outline = findNamedObject(dock.settingsPanel.contentItem, "super-switcher-border-width")
      if (switcherOutline.value || !outline.enabled) return false
      expect(outline.value === -1 && outline.widthText === "Default", "Resetting the width should select Default")
      dock.setExtensionEnabled("super-switcher", false)
      return true
    }},
    { name: "import an external extension with a settings page and declared fields", run: function() {
      if (superSwitcher || dock.savingExtension) return false
      dock.addExternalExtension(fixture + "/Custom settings")
      return true
    }},
    { name: "use the external settings page in place of its inline fields", run: function() {
      if (!dock.extensions.instanceFor("example.custom-settings") || dock.savingExtension) return false
      var content = dock.settingsPanel.contentItem
      var toggle = findControl(content, "label", "Custom example")
      expect(toggle && !findControl(content, "label", "Inline flag"),
        "An extension with a page must not show its declared fields inline")
      findAction(toggle, "Settings for Custom example").clicked()
      expect(findItem(content, function(item) { return item.text === "Flag is enabled" }),
        "The extension's page should have access to its running instance and settings")
      dock.removeExternalExtension(fixture + "/Custom settings")
      return true
    }},
    { name: "return to Extensions after removing the active external settings page", run: function() {
      if (dock.extensions.sourceFor(fixture + "/Custom settings") || dock.savingExtension) return false
      expect(dock.settingsPanel.selectedKey === "extensions", "Removing the active extension should return to Extensions")
      return true
    }},
    { name: "enable Modifier Keys as a built-in settings-only extension", run: function() {
      var content = dock.settingsPanel.contentItem
      var toggle = findControl(content, "label", "Modifier Keys")
      expect(toggle && !toggle.checked && !dock.extensions.instanceFor("modifier-keys"),
        "Modifier Keys should be opt-in")
      expect(!findControl(content, "text", "Modifier Keys"), "The disabled extension should have no sidebar entry")
      toggle.clicked()
      return true
    }},
    { name: "open Modifier Keys from the Extensions list", run: function() {
      var extension = dock.extensions.instanceFor("modifier-keys")
      if (!extension || dock.savingExtension) return false
      expect(extension.icons.length === 0 && !visibleIds(dock.extensions).includes("modifier-keys"),
        "Modifier Keys should publish no Dock icons")
      var content = dock.settingsPanel.contentItem
      findAction(findControl(content, "label", "Modifier Keys"), "Settings for Modifier Keys").clicked()
      return true
    }},
    { name: "show each keyboard's key labels and keep drafts separate before Hyprland setup", run: function() {
      var extension = dock.extensions.instanceFor("modifier-keys")
      if (extension.operation || extension.keyboards.length !== 2) return false
      var content = dock.settingsPanel.contentItem
      var picker = findItem(content, item => item.label === "Keyboard" && typeof item.changed === "function")
      var caps = findItem(content, item => item.label === "Caps Lock" && typeof item.changed === "function")
      var refresh = findAction(content, "Refresh keyboards")
      expect(refresh && picker.height > 0 && refresh.height === picker.height,
        "The refresh button should match the keyboard selector height")
      expect(picker.value === "first-keyboard" && caps.value === "caps", "The first keyboard should start at its default")
      expect(findItem(content, item => item.label === "Option") && findItem(content, item => item.label === "Command"),
        "The Apple keyboard should show Option and Command")
      expect(caps.options.map(option => option.value).join(",") === "caps,control,alt,super",
        "Each modifier should have the four mapping choices")
      caps.changed("control")
      picker.changed("second-keyboard")
      expect(caps.value === "caps", "The second keyboard should keep its own settings")
      expect(findItem(content, item => item.label === "Alt") && findItem(content, item => item.label === "Win"),
        "The PC keyboard should show Alt and Win in the same session")
      picker.changed("first-keyboard")
      expect(caps.value === "control", "Returning to the first keyboard should retain its draft")
      var copy = findControl(content, "text", "Copy load line")
      expect(extension.setup?.path === hyprlandFixtureSettings.path && copy && copy.visible,
        "First use should show the path and offer to copy the load line")
      expect(!findControl(content, "text", "Apply").enabled, "Applying mappings should wait for Hyprland setup")
      hyprlandFixtureSettings.setText(hyprlandFixtureSettings.text() + extension.setup.line + "\n")
      return true
    }},
    { name: "refresh Modifier Keys after the user adds the load line", run: function() {
      if (!hyprlandFixtureSettings.saved) return false
      findAction(dock.settingsPanel.contentItem, "Refresh keyboards").clicked()
      return true
    }},
    { name: "apply the draft after Hyprland setup", run: function() {
      var extension = dock.extensions.instanceFor("modifier-keys")
      if (extension.operation || extension.setup) return false
      var content = dock.settingsPanel.contentItem
      var apply = findControl(content, "text", "Apply")
      var copy = findControl(content, "text", "Copy load line")
      expect(apply.enabled && (!copy || !copy.visible), "The completed setup should unlock the current draft")
      apply.clicked()
      return true
    }},
    { name: "reopen Modifier Keys and restore the saved mapping", run: function() {
      var extension = dock.extensions.instanceFor("modifier-keys")
      if (extension.operation || extension.keyboards[0].overrides.caps !== "control") return false
      var content = dock.settingsPanel.contentItem
      var pageKey = dock.settingsPanel.selectedKey
      dock.settingsPanel.selectedKey = "extensions"
      dock.settingsPanel.selectedKey = pageKey
      return true
    }},
    { name: "apply restored defaults and disable the extension", run: function() {
      var extension = dock.extensions.instanceFor("modifier-keys")
      if (extension.operation) return false
      var content = dock.settingsPanel.contentItem
      var caps = findItem(content, item => item.label === "Caps Lock" && typeof item.changed === "function")
      expect(caps.value === "control", "Opening settings should reload the applied mapping")
      findControl(content, "text", "Restore Defaults").clicked()
      expect(caps.value === "caps", "Restore Defaults should stage the original mapping")
      findControl(content, "text", "Apply").clicked()
      return true
    }},
    { name: "unload Modifier Keys with its applied defaults intact", run: function() {
      var extension = dock.extensions.instanceFor("modifier-keys")
      if (extension.operation || extension.keyboards[0].overrides.caps !== undefined) return false
      dock.setExtensionEnabled("modifier-keys", false)
      return true
    }},
    { name: "select square Dock corners from General settings", run: function() {
      if (dock.extensions.instanceFor("modifier-keys") || dock.savingExtension) return false
      dock.settingsPanel.selectedKey = "general"
      var dropdown = findNamedObject(dock.settingsPanel.contentItem, "dockCornerStyle")
      var plate = findNamedObject(extensionWindow, "dockPlate")
      expect(dropdown && dropdown.options.map(function(option) { return option.value }).join(",") === "square,rounded",
        "The corner style dropdown should offer square and rounded")
      expect(dropdown.value === "rounded" && plate && plate.radius > 0,
        "Existing settings should show rounded Dock corners by default")
      dropdown.value = "square"
      dropdown.changed("square")
      return true
    }},
    { name: "apply square corners and switch back to rounded", run: function() {
      if (dock.preferences.cornerStyle !== "square") return false
      var dropdown = findNamedObject(dock.settingsPanel.contentItem, "dockCornerStyle")
      var plate = findNamedObject(extensionWindow, "dockPlate")
      expect(dropdown.value === "square" && plate.radius === 0,
        "The square selection should remove the live Dock corner radius")
      dropdown.value = "rounded"
      dropdown.changed("rounded")
      return true
    }},
    { name: "apply rounded Dock corners", run: function() {
      if (dock.preferences.cornerStyle !== "rounded") return false
      var dropdown = findNamedObject(dock.settingsPanel.contentItem, "dockCornerStyle")
      var plate = findNamedObject(extensionWindow, "dockPlate")
      expect(dropdown.value === "rounded" && plate.radius > 0,
        "The rounded selection should restore the live Dock corner radius")
      var sizeSlider = findNamedObject(dock.settingsPanel.contentItem, "dockSizeLevel")
      expect(sizeSlider && dock.preferences.sizeLevel === 6, "General settings should expose the size slider")
      sizeSlider.moved(1)
      expect(dock.preferences.displayedSizeLevel === 1 && dock.preferences.sizeLevel === 6
        && Math.abs(extensionWindow.sizeScale - 0.8) < 0.001,
        "Dragging the size slider should preview the Dock size without committing it")
      dock.settingsPanel.selectedKey = "extensions"
      return true
    }},
    { name: "clear the size preview when leaving the General page", run: function() {
      if (dock.preferences.displayedSizeLevel !== 6) return false
      expect(Math.abs(extensionWindow.sizeScale - 1.3) < 0.001,
        "Destroying General settings should restore the committed Dock size")
      dock.settingsPanel.selectedKey = "general"
      return true
    }},
    { name: "clear the size preview when releasing back onto the committed level", run: function() {
      var sizeSlider = findNamedObject(dock.settingsPanel.contentItem, "dockSizeLevel")
      if (!sizeSlider) return false
      sizeSlider.moved(2)
      expect(dock.preferences.displayedSizeLevel === 2, "Previewing another size level should update the effective size")
      sizeSlider.released(6)
      expect(dock.preferences.displayedSizeLevel === 6 && dock.preferences.sizeLevel === 6,
        "Releasing back onto the committed size should still clear the preview")
      return true
    }},
    { name: "coordinate the Dock fill and outline in dark and light themes", run: function() {
      var plate = findNamedObject(extensionWindow, "dockPlate")
      var slider = findNamedObject(dock.settingsPanel.contentItem, "dockBackgroundTransparency")
      var background = Commons.Color.background
      var foreground = Commons.Color.foreground
      var reduceMotion = Commons.Style.reduceMotion
      var revealed = extensionWindow.revealed
      try {
        extensionWindow.revealed = true
        testCompositor.rawEvent({ name: "custom", data: "harryxu.dogedock blur true" })
        for (var translucent of [true, false]) {
          Commons.Style.reduceMotion = translucent
          expect(plate.antialiasing && plate.border.width === (translucent ? 1 : 2),
            "Rounded corners should be antialiased with the outline width for the active background mode")
          for (var light of [false, true]) {
            Commons.Color.background = light ? "#fffcf0" : "#101315"
            Commons.Color.foreground = light ? "#100f0f" : "#cacccc"
            slider.moved(50)
            var base = light ? 1 : 0
            expect(plate.color.r === base && plate.color.g === base && plate.color.b === base,
              "The Dock should use pure white or black according to the current theme")
            expect(Math.abs(plate.color.a - (translucent ? 0.5 : 0.25)) < 0.01,
              "At 50 percent transparency the tint should be linear or squared for the active mode")
            if (translucent) {
              expect(Math.abs(plate.border.color.r - Commons.Color.foreground.r) < 0.01
                && Math.abs(plate.border.color.a - 0.20 * 0.5 / 0.9) < 0.01,
                "The thin outline should use the theme foreground and fade with the tint")
            } else {
              expect(plate.border.color.toString() === (light ? "#dddddd" : "#5d5d5d"),
                "At 50 percent transparency the frosted outline should use the expected opaque neutral gray")
              slider.moved(75)
              var gray = base * 0.25 + 0.73 * 0.75
              expect(Math.abs(plate.color.a - 0.0625) < 0.01
                && Math.abs(plate.border.color.r - gray) < 0.01 && plate.border.color.a === 1,
                "The slider should update both frosted tint and opaque outline before release")
            }
          }
        }
      } finally {
        dock.preferences.clearPreviews()
        Commons.Color.background = background
        Commons.Color.foreground = foreground
        Commons.Style.reduceMotion = reduceMotion
        testCompositor.rawEvent({ name: "custom", data: "harryxu.dogedock blur false" })
        extensionWindow.revealed = revealed
      }
      return true
    }},
    { name: "preview Dock background transparency without saving", run: function() {
      Commons.Style.reduceMotion = true
      var slider = findNamedObject(dock.settingsPanel.contentItem, "dockBackgroundTransparency")
      var plate = findNamedObject(extensionWindow, "dockPlate")
      expect(slider && slider.value === 10 && Math.abs(plate.color.a - 0.9) < 0.01,
        "The unchanged appearance should default to 10 percent transparency")
      slider.moved(100)
      expect(plate.color.a === 0 && plate.border.color.a === 0 && dock.preferences.backgroundTransparency === 10,
        "A full transparency preview should hide the background and outline without saving")
      slider.released(0)
      expect(plate.color.a === 1
        && dock.preferences.displayedBackgroundTransparency === dock.preferences.backgroundTransparency,
        "Releasing at zero should set an opaque background and clear the preview")
      slider.released(65)
      return true
    }},
    { name: "save the last background transparency selection", run: function() {
      if (privateFixtureSettings.savedSettings?.backgroundTransparency !== 65) {
        privateFixtureSettings.reload()
        return false
      }
      var slider = findNamedObject(dock.settingsPanel.contentItem, "dockBackgroundTransparency")
      var plate = findNamedObject(extensionWindow, "dockPlate")
      expect(slider.value === 65 && Math.abs(plate.color.a - 0.35) < 0.01,
        "The slider and background should agree with the saved percentage")
      return true
    }},
    { name: "follow the system blur and animation settings by default", run: function() {
      var dropdown = findNamedObject(dock.settingsPanel.contentItem, "dockBackgroundStyle")
      expect(dropdown && dropdown.value === "system", "Existing installs should default to Follow system")
      expect(dropdown.options.map(function(option) { return option.value }).join(",") === "translucent,blur,system",
        "The background style dropdown should offer all three modes")
      Commons.Style.reduceMotion = false
      extensionWindow.revealed = true
      testCompositor.rawEvent({ name: "custom", data: "harryxu.dogedock blur false" })
      var backdrop = findNamedObject(extensionWindow, "dockBackdrop")
      var plate = findNamedObject(extensionWindow, "dockPlate")
      expect(!extensionWindow.backgroundBlurRegion && !backdrop.item && Math.abs(plate.color.a - 0.35) < 0.01,
        "Follow system should use translucency while the compositor's blur is disabled")
      testCompositor.rawEvent({ name: "custom", data: "harryxu.dogedock blur true" })
      if (!extensionWindow.backgroundBlurRegion) return false
      expect(backdrop.item?.backdropNamespace === "dogedock-system-backdrop",
        "Follow system should map its own blur layer when compositor blur and animations are enabled")
      Commons.Style.reduceMotion = true
      expect(!extensionWindow.backgroundBlurRegion, "System mode should turn blur off when animations are disabled")
      expect(!backdrop.item && extensionWindow.visible, "Disabling animations should unmap only the blur layer")
      testCompositor.rawEvent({ name: "custom", data: "harryxu.dogedock blur false" })
      dropdown.value = "blur"
      dropdown.changed("blur")
      return true
    }},
    { name: "request manual blur with animations disabled", run: function() {
      if (dock.preferences.backgroundStyle !== "blur") return false
      var region = extensionWindow.backgroundBlurRegion
      var plate = findNamedObject(extensionWindow, "dockPlate")
      var backdrop = findNamedObject(extensionWindow, "dockBackdrop")
      expect(backdrop.item?.backdropNamespace === "harryxu-panel-blur-backdrop",
        "Explicit blur should map the layer that can enable Hyprland blur")
      expect(region && region.radius > 0 && region.radius < plate.radius && region.width < plate.width
        && region.height < plate.height && plate.border.width === 2,
        "The two-pixel rounded outline should cover the inset blur boundary")
      var blurAt65 = extensionWindow.backgroundBlurOpacity
      expect(blurAt65 > 0.8 && plate.color.a < 0.2,
        "Frosted glass should soften fine detail while letting the blurred backdrop show through")
      dock.preferences.setPreview("backgroundTransparency", 88)
      expect(extensionWindow.backgroundBlurOpacity >= 0.95 && extensionWindow.backgroundBlurOpacity < blurAt65,
        "Highly transparent glass should still soften sharp backdrop text")
      dock.preferences.setPreview("backgroundTransparency", 98)
      expect(extensionWindow.backgroundBlurOpacity > 0 && extensionWindow.backgroundBlurOpacity < 0.3,
        "The blur should fade as transparency approaches 100 percent")
      dock.preferences.setPreview("backgroundTransparency", 100)
      expect(!extensionWindow.backgroundBlurRegion && extensionWindow.backgroundBlurOpacity === 0 && plate.border.color.a === 0,
        "A fully transparent Dock should release its blur region and hide its outline")
      expect(!backdrop.item && extensionWindow.visible, "100 percent transparency should unmap only the blur layer")
      dock.preferences.setPreview("backgroundTransparency", 0)
      expect(!backdrop.item, "A fully opaque Dock should not map the blur layer")
      dock.preferences.clearPreviews()
      var dropdown = findNamedObject(dock.settingsPanel.contentItem, "dockBackgroundStyle")
      dropdown.value = "translucent"
      dropdown.changed("translucent")
      return true
    }},
    { name: "keep explicit translucency with animations enabled", run: function() {
      if (dock.preferences.backgroundStyle !== "translucent") return false
      Commons.Style.reduceMotion = false
      expect(!extensionWindow.backgroundBlurRegion, "Translucent mode should never request blur")
      expect(!findNamedObject(extensionWindow, "dockBackdrop").item,
        "Translucent mode should leave the blur layer unmapped")
      var dropdown = findNamedObject(dock.settingsPanel.contentItem, "dockBackgroundStyle")
      dropdown.value = "system"
      dropdown.changed("system")
      return true
    }},
    { name: "save the system background mode", run: function() {
      if (dock.preferences.backgroundStyle !== "system") return false
      var backdrop = findNamedObject(extensionWindow, "dockBackdrop")
      expect(!extensionWindow.backgroundBlurRegion && !backdrop.item,
        "Returning to Follow system with compositor blur off should produce a translucent background")
      testCompositor.rawEvent({ name: "custom", data: "harryxu.dogedock blur true" })
      expect(extensionWindow.backgroundBlurRegion, "Follow system should respond to compositor blur being enabled")
      dock.settingsPanel.close()
      extensionWindow.revealed = false
      expect(!extensionWindow.backgroundBlurRegion, "A hidden Dock should release its blur region")
      expect(!backdrop.item && extensionWindow.visible,
        "Auto-hide should unmap the blur layer while leaving the edge trigger available")
      return true
    }},
    { name: "preview integer Dock outline widths and cancel an unfinished drag", run: function() {
      if (!dock.settingsPanel.visible) {
        dock.settingsPanel.open(extensionWindow.screen)
        return false
      }
      var slider = findNamedObject(dock.settingsPanel.contentItem, "dockBorderWidth")
      var plate = findNamedObject(extensionWindow, "dockPlate")
      expect(slider && slider.integer && slider.minimum === 0 && slider.maximum === 5 && slider.step === 1,
        "The outline slider should have six integer positions")
      expect(slider.value === 2 && plate.border.width === 2,
        "The outline slider should show the existing frosted outline width when no value is saved")
      slider.dragging = true
      slider.liveValue = 0
      slider.moved(0)
      expect(plate.border.width === 0 && dock.preferences.borderWidth === -1 && extensionWindow.backgroundBlurRegion,
        "A zero-width preview should remove only the outline without committing the change")
      dock.settingsPanel.close()
      expect(!slider.dragging && dock.preferences.displayedBorderWidth === dock.preferences.borderWidth
        && dock.preferences.borderWidth === -1,
        "Closing settings should discard the outline preview")
      return true
    }},
    { name: "save a zero-width Dock outline", run: function() {
      if (!dock.settingsPanel.visible) {
        dock.settingsPanel.open(extensionWindow.screen)
        return false
      }
      var slider = findNamedObject(dock.settingsPanel.contentItem, "dockBorderWidth")
      var plate = findNamedObject(extensionWindow, "dockPlate")
      slider.released(0)
      expect(slider.value === 0 && plate.border.width === 0
        && dock.preferences.displayedBorderWidth === dock.preferences.borderWidth,
        "Releasing at zero should keep the outline hidden")
      return true
    }},
    { name: "apply the selected outline width across background styles", run: function() {
      if (privateFixtureSettings.savedSettings?.borderWidth !== 0) {
        privateFixtureSettings.reload()
        return false
      }
      var slider = findNamedObject(dock.settingsPanel.contentItem, "dockBorderWidth")
      var plate = findNamedObject(extensionWindow, "dockPlate")
      slider.adjust(1)
      expect(slider.value === 1 && plate.border.width === 1, "Keyboard adjustment should use one-pixel steps")
      slider.released(5)
      expect(slider.value === 5 && plate.border.width === 5, "Releasing at five should apply the maximum width")
      Commons.Style.reduceMotion = true
      expect(!extensionWindow.backgroundBlurRegion && plate.border.width === 5,
        "Disabling blur should preserve a custom outline width")
      for (var invalid of [-1, 1.5, 6, "3"]) dock.preferences.setBorderWidth(invalid)
      expect(dock.preferences.borderWidth === 5, "Invalid widths should not change the preference")
      return true
    }},
    { name: "persist the last Dock outline width", run: function() {
      if (privateFixtureSettings.savedSettings?.borderWidth !== 5) {
        privateFixtureSettings.reload()
        return false
      }
      expect(privateFixtureSettings.savedSettings.backgroundTransparency === 65,
        "Saving outline thickness should preserve the transparency setting")
      return true
    }},
    { name: "select Folio as the fixture's default file manager", run: function() {
      mimeDefaults.setText("[Default Applications]\ninode/directory=folio.desktop;\n")
      return true
    }},
    { name: "open the Trash menu's Open action in Folio", run: function() {
      if (!mimeDefaults.saved || !trashSlot() || trash.openTrash.running) return false
      extensionWindow.popup.openExtensionMenu(trashSlot())
      findControl(extensionWindow.popup.anchoredView, "text", "Open").clicked()
      expect(!extensionWindow.popup.anchoredView, "Open should dismiss the Trash menu")
      return true
    }},
    { name: "finish launching the default file manager", run: function() {
      return !trash.openTrash.running
    }}
  ]

  Timer {
    interval: 50
    running: true
    repeat: true
    onTriggered: {
      var check = test.checks[test.step]
      try {
        if (!check.run()) {
          if (++test.attempts >= 80) throw new Error("Timed out")
          return
        }
        console.log("PASS: " + check.name)
        test.attempts = 0
        if (++test.step === test.checks.length) {
          stop()
          console.log("PASS: DogeDock extension integration")
          Qt.quit()
        }
      } catch (error) {
        console.error("FAIL: " + check.name + ": " + error)
        stop()
        Qt.exit(1)
      }
    }
  }
}
