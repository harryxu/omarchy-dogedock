import QtQuick
import Quickshell
import qs.Commons as Commons
import "DogeDock" as Doge

Scope {
  id: harness

  property string suiteName: ""
  property var checks: []
  property var onToggleMenu: null
  readonly property string fixture: Quickshell.env("DOGEDOCK_TEST_ROOT")
  readonly property alias compositor: testCompositor
  readonly property alias dock: dock
  readonly property alias dockService: dock
  readonly property alias dockView: extensionWindow
  readonly property alias testWindow: testWindow
  readonly property alias shellApi: shellApi
  readonly property alias library: library
  readonly property alias explicitBackdrop: testExplicitBackdrop
  readonly property alias systemBackdrop: testSystemBackdrop
  readonly property alias dockSurface: testDockSurface
  readonly property alias overlaySurface: testOverlaySurface
  readonly property alias appGridOverlay: testAppGridOverlay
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
      dock: harness.dockService
      screen: modelData
      explicitBackdrop: testExplicitBackdrop
      systemBackdrop: testSystemBackdrop
    }
  }

  component TestOverlay: FloatingWindow {
    id: surface

    property var targetScreen: null
    property string surfaceNamespace: ""
    property bool open: false
    property int maxWidth: 370
    property Component cardComponent: null

    signal dismissed()
    signal shown()

    screen: targetScreen
    visible: open && !!targetScreen
    implicitWidth: Math.min(Commons.Style.space(maxWidth), targetScreen ? targetScreen.width : Commons.Style.space(maxWidth))
    implicitHeight: cardLoader.item ? Math.ceil(cardLoader.item.implicitHeight) : 0
    color: "transparent"
    onVisibleChanged: if (visible) shown()

    Loader {
      id: cardLoader

      anchors.fill: parent
      sourceComponent: surface.cardComponent
    }
  }

  Component {
    id: testOverlaySurface
    TestOverlay {}
  }

  Doge.Dock {
    id: dock

    shell: shellApi
    manifest: ({ id: "harryxu.dogedock" })
    compositor: testCompositor
    dockWindowComponent: testDockSurface
    overlaySurfaceComponent: TestOverlay {
      required targetScreen
      required surfaceNamespace
      required open
      required maxWidth
      required cardComponent
    }
  }

  Window {
    id: testWindow

    width: 1280
    height: 800
    visible: true

    Doge.DockView {
      id: extensionWindow

      anchors.fill: parent
      dock: harness.dockService
      screen: Quickshell.screens[0]
      explicitBackdrop: testExplicitBackdrop
      systemBackdrop: testSystemBackdrop
    }
  }

  QtObject {
    id: shellApi

    property alias appLibrary: library
    property var toggledMenu: []

    function toggle(id, payload) {
      toggledMenu = [id, payload]
      if (harness.onToggleMenu) harness.onToggleMenu(id, payload)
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

  Component {
    id: testAppGridOverlay

    Item {
      id: surface

      property var grid: null
      readonly property Item panelContentItem: panel.contentItem

      FloatingWindow {
        id: panel

        visible: !!surface.grid && surface.grid.opened && !!surface.grid.targetScreen
        screen: surface.grid ? surface.grid.targetScreen : null
        implicitWidth: surface.grid ? surface.grid.cardWidth : 1
        implicitHeight: surface.grid ? surface.grid.cardHeight : 1
        color: "transparent"

        Loader {
          anchors.fill: parent
          sourceComponent: surface.grid ? surface.grid.panelComponent : null
        }
      }

      FloatingWindow {
        visible: !!surface.grid && surface.grid.opened && surface.grid.dragging && !!surface.grid.targetScreen
        screen: surface.grid ? surface.grid.targetScreen : null
        implicitWidth: surface.grid ? surface.grid.iconSize : 1
        implicitHeight: surface.grid ? surface.grid.iconSize : 1
        color: "transparent"

        Loader {
          anchors.fill: parent
          sourceComponent: surface.grid ? surface.grid.dragComponent : null
        }
      }
    }
  }

  function expect(condition, message) {
    if (!condition) throw new Error(message)
  }

  function findItem(item, matches) {
    if (!item) return null
    if (matches(item)) return item
    for (var child of item.children || []) {
      var match = findItem(child, matches)
      if (match) return match
    }
    return null
  }

  function findControl(item, propertyName, value) {
    return findItem(item, function(item) { return item[propertyName] === value && typeof item.clicked === "function" })
  }

  function findAction(item, accessibleName) {
    return findItem(item, function(item) {
      return item.Accessible && item.Accessible.name === accessibleName && typeof item.clicked === "function"
    })
  }

  function findNamedObject(item, name) {
    if (!item) return null
    if (item.objectName === name) return item
    for (var child of item.children || []) {
      var match = findNamedObject(child, name)
      if (match) return match
    }
    for (var data of item.data || []) if (data.objectName === name) return data
    return null
  }

  function visibleIds(loader) {
    var ids = []
    for (var i = 0; i < loader.model.count; i++) ids.push(loader.model.get(i).extensionId)
    return ids.join(",")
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

  Timer {
    interval: 50
    running: harness.checks.length > 0
    repeat: true
    onTriggered: {
      var check = harness.checks[harness.step]
      try {
        if (!check.run()) {
          if (++harness.attempts >= 80) throw new Error("Timed out")
          return
        }
        console.log("PASS: " + check.name)
        harness.attempts = 0
        if (++harness.step === harness.checks.length) {
          stop()
          console.log("PASS: " + harness.suiteName)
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
