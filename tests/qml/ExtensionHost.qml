import QtQuick
import Quickshell
import "DogeDock" as Doge

ShellRoot {
  id: test

  readonly property string fixture: harness.fixture
  readonly property var dock: harness.dock
  readonly property var extensionWindow: harness.dockView
  readonly property string firstPath: fixture + "/First # extension"
  readonly property string secondPath: fixture + "/Second"
  readonly property var first: external.instanceFor("example.first")
  readonly property string multiPath: fixture + "/Multi"
  readonly property var multi: external.instanceFor("example.multi")
  readonly property string firstFolder: fixture + "/First # folder % ready"
  readonly property string helloPath: fixture + "/Hello # extension %"
  readonly property var hello: dock.extensions.instanceFor("helloext")
  readonly property var trash: dock.extensions.instanceFor("trash")
  property var originalHelloView: null
  property var secondDock: null
  property var originalFirst: null
  property string projectsKey: ""

  onTrashChanged: if (trash) trash.confirmationSurfaceComponent = harness.overlaySurface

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

  Component {
    id: additionalDock

    Doge.DockView {
      width: 1280
      height: 800
      dock: harness.dockService
      screen: Quickshell.screens[0]
      explicitBackdrop: harness.explicitBackdrop
      systemBackdrop: harness.systemBackdrop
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

  function expect(condition, message) { harness.expect(condition, message) }
  function findItem(item, matches) { return harness.findItem(item, matches) }
  function findControl(item, propertyName, value) { return harness.findControl(item, propertyName, value) }
  function findAction(item, accessibleName) { return harness.findAction(item, accessibleName) }
  function findNamedObject(item, name) { return harness.findNamedObject(item, name) }
  function visibleIds(loader) { return harness.visibleIds(loader) }
  function importDirectory(path) { harness.importDirectory(path) }

  TestHarness {
    id: harness

    suiteName: "DogeDock extension host integration"

    checks: [
      { name: "open the Extensions settings page", run: function() {
        if (!dock.settingsPanel.visible) {
          dock.settingsPanel.open(Quickshell.screens[0])
          return false
        }
        var button = findControl(dock.settingsPanel.contentItem, "text", "Extensions")
        expect(button, "Missing Extensions navigation button")
        button.clicked()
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
        return true
      }},
      { name: "unload disabled external extension and load configurable multi-icon extension", run: function() {
        if (first || visibleIds(external) !== "example.second,example.second") return false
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
        if (!instance || !toggle || dock.extensions.saving) return false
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
        if (dock.extensions.saving || visibleIds(dock.extensions) !== "trash") return false
        expect(!extensionWindow.popup.open, "Removing an icon should close its open menu")
        var editor = findItem(dock.settingsPanel.contentItem, function(item) {
          return typeof item.accepted === "function" && item.Accessible.name === "Icon limit"
        })
        expect(editor && editor.text === "5", "The number editor should show its default")
        editor.text = "3oops"
        editor.accepted()
        expect(!dock.extensions.saving, "Invalid numeric text should not be saved")
        editor.text = "1.5e1"
        editor.accepted()
        return true
      }},
      { name: "edit a choice defined by the extension", run: function() {
        var instance = dock.extensions.instanceFor("example.multi")
        if (dock.extensions.saving || instance.settings.limit !== 15) return false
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
        if (dock.extensions.saving || instance.settings.palette !== "cool") return false
        var toggle = findControl(dock.settingsPanel.contentItem, "label", "Multi Example")
        expect(toggle.checked, "An enabled extension can have no icons")
        toggle.clicked()
        return true
      }},
      { name: "unload the external extension after disabling it", run: function() {
        if (dock.extensions.saving || dock.extensions.instanceFor("example.multi")) return false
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
        if (dock.extensions.saving || !dock.extensions.saveError) return false
        expect(!dock.extensions.sourceFor(firstFolder), "Invalid imports must not be saved")
        importDirectory(fixture + "/Bad JSON")
        return true
      }},
      { name: "reject a missing QML entry point", run: function() {
        if (dock.extensions.saving || !dock.extensions.saveError) return false
        importDirectory(fixture + "/Missing entry")
        return true
      }},
      { name: "reject entry point traversal", run: function() {
        if (dock.extensions.saving || !dock.extensions.saveError) return false
        importDirectory(fixture + "/Traversal")
        return true
      }},
      { name: "reject reserved IDs", run: function() {
        if (dock.extensions.saving || !dock.extensions.saveError) return false
        importDirectory(fixture + "/Reserved")
        return true
      }},
      { name: "finish rejecting invalid manifests", run: function() {
        if (dock.extensions.saving || !dock.extensions.saveError) return false
        importDirectory(fixture + "/Bad settings import")
        return true
      }},
      { name: "reject invalid settings before adding the hello example", run: function() {
        if (dock.extensions.saving || !dock.extensions.saveError) return false
        expect(!dock.extensions.sourceFor(fixture + "/Bad settings import"), "Invalid settings must not be imported")
        importDirectory(helloPath)
        return true
      }},
      { name: "import and enable the uninstalled hello example", run: function() {
        if (dock.extensions.saving || !hello) return false
        expect(!dock.extensions.saveError && hello.icons.length === 0, "A valid import starts with default settings")
        expect(dock.extensions.settingsSources.some(function(source) { return source.reference === helloPath }),
          "External extensions belong in the same settings list")
        importDirectory(helloPath + "/")
        return true
      }},
      { name: "reject the same directory twice", run: function() {
        if (dock.extensions.saving || !dock.extensions.saveError) return false
        expect(dock.extensions.entries.filter(function(entry) { return entry.reference === helloPath }).length === 1,
          "Import must not duplicate the path")
        importDirectory(fixture + "/Duplicate hello")
        return true
      }},
      { name: "reject a duplicate ID even from another directory", run: function() {
        if (dock.extensions.saving || !dock.extensions.saveError) return false
        expect(!dock.extensions.sourceFor(fixture + "/Duplicate hello"), "Duplicate IDs must not be saved")
        dock.extensions.setSetting(helloPath, "names", ["Alice", "张三", "Alice", "<img>", "😀 Smile", "  "])
        return true
      }},
      { name: "render a text icon for each nonblank name", run: function() {
        if (dock.extensions.saving || hello.icons.length !== 5) return false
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
        secondDock = additionalDock.createObject(harness.testWindow.contentItem)
        dock.extensions.setSetting(helloPath, "names", ["😀 Smile", "<img>", "Alice", "张三", "Alice", "  "])
        return true
      }},
      { name: "preserve custom visuals on reorder and create separate visuals for each Dock", run: function() {
        if (dock.extensions.saving || hello.icons[0].tooltip !== "😀 Smile") return false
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
        dock.extensions.setEnabled(helloPath, false)
        return true
      }},
      { name: "disable an external extension and retain its names", run: function() {
        if (dock.extensions.saving || hello) return false
        expect(!findNamedObject(extensionWindow, "helloInitial"), "Disabling must destroy the extension's visual instances")
        expect(dock.extensions.sourceFor(helloPath).resolved.values.names.length === 6, "Disabling must retain settings")
        dock.extensions.setEnabled(helloPath, true)
        return true
      }},
      { name: "restore the example and remove it through its settings control", run: function() {
        if (dock.extensions.saving || !hello || hello.icons.length !== 5) return false
        var toggle = findControl(dock.settingsPanel.contentItem, "label", "Hello Extension")
        expect(toggle, "The external extension must have a standard enable switch")
        var remove = findAction(toggle, "Remove Hello Extension")
        expect(remove && remove.visible, "External extensions must offer Remove")
        remove.clicked()
        return true
      }},
      { name: "unload and forget the removed extension", run: function() {
        if (dock.extensions.saving || hello || dock.extensions.sourceFor(helloPath)) return false
        expect(!dock.extensions.entries.some(function(entry) { return entry.reference === helloPath }),
          "Removal must drop the saved entry and its settings")
        importDirectory(fixture + "/Legacy menu")
        return true
      }},
      { name: "exercise legacy createMenu sessions and keep open on true", run: function() {
        var legacy = dock.extensions.instanceFor("example.legacy-menu")
        if (dock.extensions.saving || !legacy) return false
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
        dock.extensions.removeExternal(fixture + "/Legacy menu")
        return true
      }},
      { name: "remove the temporary legacy menu fixture before continuing", run: function() {
        return !dock.extensions.saving && !dock.extensions.instanceFor("example.legacy-menu")
          && !dock.extensions.sourceFor(fixture + "/Legacy menu")
      }},
      { name: "import an external extension with a settings page and declared fields", run: function() {
        if (dock.extensions.saving) return false
        dock.extensions.addExternal(fixture + "/Custom settings")
        return true
      }},
      { name: "use the external settings page in place of its inline fields", run: function() {
        if (!dock.extensions.instanceFor("example.custom-settings") || dock.extensions.saving) return false
        var content = dock.settingsPanel.contentItem
        var toggle = findControl(content, "label", "Custom example")
        expect(toggle && !findControl(content, "label", "Inline flag"),
          "An extension with a page must not show its declared fields inline")
        findAction(toggle, "Settings for Custom example").clicked()
        expect(findItem(content, function(item) { return item.text === "Flag is enabled" }),
          "The extension's page should have access to its running instance and settings")
        dock.extensions.removeExternal(fixture + "/Custom settings")
        return true
      }},
      { name: "return to Extensions after removing the active external settings page", run: function() {
        if (dock.extensions.sourceFor(fixture + "/Custom settings") || dock.extensions.saving) return false
        expect(dock.settingsPanel.selectedKey === "extensions", "Removing the active extension should return to Extensions")
        return true
      }}
    ]
  }
}
