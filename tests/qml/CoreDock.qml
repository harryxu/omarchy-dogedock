import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons as Commons
import "DogeDock" as Doge

ShellRoot {
  id: test

  readonly property string fixture: harness.fixture
  readonly property int appPid: Number(Quickshell.env("DOGEDOCK_TEST_APP_PID"))
  readonly property int titleMatchedPid: Number(Quickshell.env("DOGEDOCK_TEST_TITLE_MATCHED_PID"))
  readonly property var dock: harness.dock
  readonly property var extensionWindow: harness.dockView
  readonly property var testCompositor: harness.compositor
  readonly property var shellApi: harness.shellApi
  readonly property var library: harness.library
  readonly property var trash: dock.extensions.instanceFor("trash")
  readonly property var folders: dock.extensions.instanceFor("folders")

  onTrashChanged: if (trash) trash.confirmationSurfaceComponent = harness.overlaySurface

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

  Doge.DockFileDrop {
    id: fileDrop

    appIds: ["dogedock-test-text", "missing"]
    slotAt: function() { return null }
  }

  Doge.AppGrid {
    id: launcher

    shell: harness.shellApi
    service: harness.dock
    surfaceComponent: harness.appGridOverlay
  }

  function expect(condition, message) { harness.expect(condition, message) }
  function findItem(item, matches) { return harness.findItem(item, matches) }
  function findControl(item, propertyName, value) { return harness.findControl(item, propertyName, value) }
  function findNamedObject(item, name) { return harness.findNamedObject(item, name) }

  function appImageLauncherRow() {
    return findItem(extensionWindow, function(view) {
      return view.visible && view.objectName === "createAppImageLauncher"
    })
  }

  function folderPaths() {
    var paths = []
    for (var i = 0; i < dock.extensions.model.count; i++) {
      var row = dock.extensions.model.get(i)
      if (row.extensionId === "folders") paths.push(dock.extensions.iconFor(row.iconKey).tooltip)
    }
    return paths.join("|")
  }

  TestHarness {
    id: harness

    suiteName: "DogeDock core integration"
    onToggleMenu: function() { launcher.open() }

    checks: [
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
        expect(!dock.extensions.sourceFor(fixture + "/Hello # extension %"), "The example must not install automatically")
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
        dock.extensions.setEnabled("trash", false)
        return true
      }},
      { name: "save a default extension without losing the other defaults", run: function() {
        if (dock.extensions.saving || trash) return false
        expect(folders && folderPaths() === fixture + "/home/Downloads", "Saving Trash must preserve default Folders settings")
        privateFixtureSettings.setText(JSON.stringify({ sizeLevel: 6, extensions: [] }))
        return true
      }},
      { name: "respect an explicitly empty extension list", run: function() {
        if (dock.extensions.entries.length !== 0 || trash || folders) return false
        privateFixtureSettings.setText(JSON.stringify({
          sizeLevel: 6,
          future: "preserve this",
          extensions: []
        }))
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
        expect(launcher.panelContentItem && launcher.panelView, "The app grid should load its panel into the window")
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
      { name: "reopen an AppImage with a changed class and matching title", run: function() {
        testCompositor.setToplevels([
          { wayland: { appId: "portable-ide", title: "Portable Editor" },
            workspace: { id: 1 }, lastIpcObject: { pid: 101 } },
        ])
        expect(dock.trackedWindows[0].hasEntry, "The title should already match the older launcher")
        return true
      }},
      { name: "refresh the launcher class while the AppImage is running", run: function() {
        var item = dock.items.find(function(candidate) {
          return candidate.windows.length && candidate.windows[0].pid === 101
        })
        if (!item || dock.entryFor(item)?.startupClass !== "portable-ide") return false
        testCompositor.setToplevels([])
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
        var dialog = findItem(dock.forceQuit, function(item) { return item.surfaceNamespace === "dogedock-force-quit" })
        expect(dialog && dialog.window && dialog.window.visible, "The Force Quit dialog surface should open")
        expect(dialog.cancelText === Commons.I18n.t("common.cancel"), "The Force Quit dialog should use the localized cancel label")
        dialog.window.dismissed()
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
      { name: "open General settings for appearance checks", run: function() {
        if (!dock.settingsPanel.visible) {
          dock.settingsPanel.open(Quickshell.screens[0])
          return false
        }
        dock.settingsPanel.selectedKey = "general"
        return true
      }},
      { name: "select square Dock corners from General settings", run: function() {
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
      }}
    ]
  }
}
